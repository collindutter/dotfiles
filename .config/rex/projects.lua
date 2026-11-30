-- Project picker. Each project is a git repository with its own session,
-- labeled with the repository's folder name. Picking one shows its session,
-- creating it at the repository when there is none, then offers its worktrees.
-- The focused terminal's repository comes first, so Return picks a worktree
-- of the project at hand.

local util = require("util")
local worktrees = require("worktrees")
local checked, view, tilde, show = util.checked, util.view, util.tilde, util.show

local function basename(path)
	return path:match("([^/]+)/*$") or path
end

-- Repositories zoxide knows, most frecent first. A linked worktree's .git is
-- a file, so asking find for .git folders keeps only main checkouts. find
-- prints the paths that match in the order given and complains about the
-- rest, so its exit status means nothing here.
local function repos(path)
	local argv = { "find" }
	for dir in util.run({ "zoxide", "query", "--list" }, { env = { PATH = path }, timeout = 10 }):gmatch("[^\n]+") do
		table.insert(argv, dir .. "/.git")
	end
	if #argv == 1 then
		return {}
	end
	for _, arg in ipairs({ "-maxdepth", "0", "-type", "d" }) do
		table.insert(argv, arg)
	end
	local r = checked(rex.exec(argv, { timeout = 10 }))
	local list = {}
	for git_dir in r.stdout:gmatch("[^\n]+") do
		table.insert(list, git_dir:match("^(.*)/%.git$"))
	end
	return list
end

-- The main checkout of the focused terminal's repository, also from inside
-- a linked worktree, or nil.
local function current_repo(ctx, path)
	local ok, cwd = pcall(worktrees.focused_cwd, ctx)
	local r = ok
		and rex.exec(
			{ "git", "rev-parse", "--path-format=absolute", "--git-common-dir" },
			{ cwd = cwd, env = { PATH = path }, timeout = 10 }
		)
	return r and r.ok and r.stdout:match("^(.*)/%.git%s*$") or nil
end

local function sessions_by_label()
	local by_label = {}
	for _, s in ipairs(checked(rex.call("session.list")).sessions or {}) do
		by_label[s.label] = s.session_id
	end
	return by_label
end

-- The project's session and a terminal in it for workmux to start from: the
-- first block of its first window, or the shell a new session starts with.
local function project_session(dir, session_id)
	if not session_id then
		session_id = checked(rex.call("session.create", {
			label = basename(dir),
			initial_windows = {
				{
					layout = rex.layout.block({
						flavor = "com.superlogical.terminal.shell",
						options = { cwd = dir },
					}),
				},
			},
		})).session_id
	end
	-- Actions are attached only to the sessions there were when the config
	-- loaded, and viewing one needs an attachment.
	checked(rex.call("session.attach", { session_id = session_id }))
	local window = (view(session_id).windows or {})[1]
	local layer = window and (window.layers or {})[1]
	local block = layer and (layer.blocks or {})[1]
	return { session_id = session_id, block_id = block and block.block_id }
end

rex.action({
	name = "project",
	title = "Project: Open",
	description = "Pick a git repository zoxide knows, show its session, creating it if needed, then pick a worktree in it.",
	run = function(ctx)
		local path = util.login_path()
		local open = sessions_by_label()
		local current = current_repo(ctx, path)
		local items = {}
		local function add(dir, detail)
			table.insert(items, {
				id = dir,
				title = basename(dir),
				subtitle = tilde(dir),
				icon = "folder",
				detail = detail or (open[basename(dir)] and "open" or nil),
			})
		end
		if current then
			add(current, "current")
		end
		for _, dir in ipairs(repos(path)) do
			if dir ~= current then
				add(dir)
			end
		end
		local dir, why = rex.ui.pick({ title = "Project", placeholder = "Filter projects", items = items })
		if dir == nil then
			if why == "cancelled" then
				return
			end
			error("project picker: " .. why, 0)
		end

		local target = project_session(dir, open[basename(dir)])
		show(ctx, { session_id = target.session_id })
		if not target.block_id then
			return
		end
		return worktrees.pick(ctx, target, dir, path)
	end,
})
