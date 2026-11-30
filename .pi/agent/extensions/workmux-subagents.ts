/**
 * Publishes pi-subagents activity as pi-suba's `suba:activity` event, so the
 * stock workmux-status extension keeps the pane "working" while children run.
 *
 * Follows pi-subagents' "Refresh a host view without polling" recipe: read RPC
 * `status` on startup and whenever a job event fires, coalescing bursts.
 * `fleet.totalActive` counts running, queued, and pending children, which
 * matches workmux's rule that waiting children are not active.
 */

import { randomUUID } from "node:crypto";
import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";

const RPC_REQUEST = "subagents:rpc:v1:request";
const RPC_READY = "subagents:rpc:v1:ready";
const RPC_REPLY_PREFIX = "subagents:rpc:v1:reply:";
const CHANGE_EVENTS = [
  RPC_READY,
  "subagent:jobs-changed",
  "subagent:async-started",
  "subagent:async-complete",
  "subagent:child-status",
  "subagent:process-terminal",
];
const REPLY_TIMEOUT_MS = 5_000;
const COALESCE_MS = 250;

export default function (pi: ExtensionAPI) {
  let enabled = false;
  let lastCount: number | undefined;
  let reading = false;
  let rereadQueued = false;
  let forcePublish = false;
  let timer: ReturnType<typeof setTimeout> | undefined;

  function readActiveCount(): Promise<number | undefined> {
    return new Promise((resolve) => {
      const requestId = randomUUID();
      let unsubscribe: (() => void) | void;
      const finish = (count: number | undefined) => {
        clearTimeout(timeout);
        if (typeof unsubscribe === "function") unsubscribe();
        resolve(count);
      };
      const timeout = setTimeout(() => finish(undefined), REPLY_TIMEOUT_MS);
      unsubscribe = pi.events.on(RPC_REPLY_PREFIX + requestId, (reply) => {
        const count = (reply as { success?: boolean; data?: { fleet?: { totalActive?: unknown } } })
          ?.data?.fleet?.totalActive;
        finish(typeof count === "number" && Number.isSafeInteger(count) && count >= 0 ? count : undefined);
      });
      pi.events.emit(RPC_REQUEST, {
        version: 1,
        requestId,
        method: "status",
        source: { extension: "workmux-subagents" },
      });
    });
  }

  async function read() {
    reading = true;
    try {
      do {
        rereadQueued = false;
        const count = await readActiveCount();
        // A failed read keeps the last published count; the next event retries.
        if (!enabled || count === undefined) continue;
        if (count !== lastCount || forcePublish) {
          forcePublish = false;
          lastCount = count;
          pi.events.emit("suba:activity", { activeCount: count });
        }
      } while (rereadQueued && enabled);
    } finally {
      reading = false;
    }
  }

  function schedule(force = false) {
    if (!enabled) return;
    forcePublish ||= force;
    if (reading) {
      rereadQueued = true;
      return;
    }
    if (timer) return;
    timer = setTimeout(() => {
      timer = undefined;
      void read();
    }, COALESCE_MS);
  }

  for (const event of CHANGE_EVENTS) pi.events.on(event, () => schedule());
  pi.events.on("suba:activity:request", () => schedule(true));

  pi.on("session_start", (_event, ctx) => {
    // Match workmux-status: only the interactive session owning the pane reports.
    enabled = ctx.hasUI && ctx.mode !== "rpc";
    lastCount = undefined;
    schedule(true);
  });

  pi.on("session_shutdown", () => {
    enabled = false;
    if (timer) clearTimeout(timer);
    timer = undefined;
  });
}
