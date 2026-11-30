local M = {}

-- Rex calls return nil and an error message on failure. Raise it instead.
function M.checked(result, err)
	if err ~= nil then
		error(err, 0)
	end
	return result
end

function M.view(session_id)
	return M.checked(rex.call("session.view", { session_id = session_id }))
end

-- The window, block view and layer of the caller's terminal, or nil.
function M.caller_block(ctx)
	if not (ctx.session_id and ctx.block_id) then
		return nil
	end
	for _, w in ipairs(M.view(ctx.session_id).windows or {}) do
		for _, layer in ipairs(w.layers or {}) do
			for _, b in ipairs(layer.blocks or {}) do
				if b.block_id == ctx.block_id then
					return w, b, layer
				end
			end
		end
	end
	return nil
end

function M.tilde(path)
	local home = os.getenv("HOME")
	return home and path:sub(1, #home) == home and "~" .. path:sub(#home + 1) or path
end

-- A server started by launchd has only the system PATH, so take it from the
-- login shell, where tools like workmux are installed.
function M.login_path()
	local r = rex.exec({ os.getenv("SHELL") or "/bin/sh", "-l", "-c", 'printf %s "$PATH"' }, { timeout = 10 })
	return r and r.ok and r.stdout ~= "" and r.stdout or error("could not read PATH from the login shell", 0)
end

function M.run(argv, opts)
	local r = M.checked(rex.exec(argv, opts))
	if not r.ok then
		error(table.concat(argv, " ") .. " failed: " .. (r.stderr ~= "" and r.stderr or r.stdout), 0)
	end
	return r.stdout
end

-- Ask the app to show a session or window. It shows its own selection, not
-- the server's active window. An app that ran the action takes queued actions;
-- from the CLI, it accepts them only with Remote Control on.
function M.show(ctx, args)
	if ctx.origin == "key" or ctx.origin == "palette" then
		rex.client.queue("session.select", args)
		return
	end
	local _, b = M.caller_block(ctx)
	local client_id = b and b.owner
	if not client_id then
		local r = M.checked(rex.call("target.resolve", { kinds = { "client" }, queries = { "" } })).results[1]
		client_id = r.client_id or error("no app to show it in: " .. tostring(r.reason or r.status), 0)
	end
	M.checked(rex.call("client.perform", {
		client_id = client_id,
		action = "session.select",
		args = args,
		origin = ctx.origin,
	}))
end

return M
