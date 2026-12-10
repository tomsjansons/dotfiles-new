vim.pack.add({ { src = "https://github.com/sontungexpt/url-open" } })

require("url-open").setup({ native_mapping = false })

local BEGHU = "https://beghu.dev"

-- "owner/repo" from a git remote URL or a GitHub URL:
-- git@github.com:owner/repo.git, https://github.com/owner/repo, ssh://git@github.com/owner/repo.git
local function repo_of_remote(remote)
	remote = vim.trim(remote or ""):gsub("%.git$", ""):gsub("/$", "")
	return remote:match("[:/]([^/:]+/[^/:]+)$")
end

-- Successful lookups only, so a failed SSH call is retried next time.
local repo_cache = {}

local function local_origin(dir)
	local root = dir and vim.fn.isdirectory(dir) == 1 and vim.fs.root(dir, ".git")
	if not root then
		return nil
	end
	if not repo_cache[root] then
		local out = vim.system({ "git", "-C", root, "remote", "get-url", "origin" }, { text = true }):wait()
		repo_cache[root] = out.code == 0 and repo_of_remote(out.stdout) or nil
	end
	return repo_cache[root]
end

-- origin of `path` on another machine, over the same SSH connection t3code-nvim uses.
local function remote_origin(key, machine, path)
	local id = machine .. ":" .. path
	if repo_cache[id] then
		return repo_cache[id]
	end
	local ok, res = pcall(function()
		return vim.system(
			{ vim.env.T3CODE_NVIM_BIN or "t3code-nvim", "term", "--key", key, "--machine", machine, "--cwd", path, "--print" },
			{ text = true }
		):wait(5000)
	end)
	local ssh = ok and res.code == 0 and vim.split(res.stdout, "\n")[1] or ""
	if not ssh:match("^ssh ") then
		return nil
	end
	-- drop the tty flag and the login-shell command, run git instead
	ssh = ssh:gsub(" %-tt", ""):gsub(" '[^']*'$", "")
	local cmd = ssh:gsub(" %-%-", " -o BatchMode=yes --", 1) .. " git -C " .. vim.fn.shellescape(path) .. " remote get-url origin"
	local out = vim.system({ "sh", "-c", cmd }, { text = true }):wait(10000)
	repo_cache[id] = out.code == 0 and repo_of_remote(out.stdout) or nil
	return repo_cache[id]
end

-- The t3code.nvim thread the current buffer shows (its chat, reply, or the row under the
-- cursor in the thread list), as its list row and chat meta.
local function t3_thread()
	local t3, list = package.loaded["t3"], package.loaded["t3.list"]
	if not (t3 and list) then
		return nil
	end
	local buf = vim.api.nvim_get_current_buf()
	local chat = t3.chat_of and t3.chat_of(buf)
	if chat then
		return list.rows[chat.key] or {}, chat.meta or {}, chat.key
	end
	if vim.api.nvim_buf_get_name(buf) == "t3://threads" then
		local row, key = list.current_row()
		if row then
			return row, {}, key
		end
	end
end

local function thread_repo()
	local row, meta, key = t3_thread()
	if not row then
		return nil
	end
	for _, pr in ipairs(type(row.pullRequests) == "table" and row.pullRequests or {}) do
		local repo = type(pr.url) == "string" and pr.url:match("^https?://[^/]+/([^/]+/[^/]+)/")
		if repo then
			return repo
		end
	end
	local path = row.worktreePath or meta.worktree or row.project_root
	if type(path) ~= "string" or path == "" then
		return nil
	end
	local is_local = row.env_local
	if is_local == nil then
		is_local = meta.local_
	end
	if is_local ~= false then
		return local_origin(path)
	end
	local machine = row.env_label or meta.machine
	return machine and remote_origin(key, machine, path)
end

-- "owner/repo" for #123: the t3code.nvim thread's repo, else the current buffer's git repo
-- (falls back to cwd).
local function current_repo()
	local repo = thread_repo()
	if repo then
		return repo
	end
	local name = vim.api.nvim_buf_get_name(0)
	local dir = name ~= "" and vim.fs.dirname(name) or nil
	return local_origin(dir) or local_origin(vim.fn.getcwd())
end

-- Find the first match of `pattern` in `line` that spans cursor column `col` (1-based).
local function match_at_cursor(line, col, pattern)
	local init = 1
	while true do
		local s, e = line:find(pattern, init)
		if not s then
			return nil
		end
		if col >= s and col <= e then
			return line:sub(s, e)
		end
		init = e + 1
	end
end

local GH_URL = "https?://github%.com/[%w%-_.]+/[%w%-_.]+/[%a]+/%d+"

-- GitHub issue/PR URL -> beghu.dev URL, else nil.
local function beghu_of_github(gh)
	local repo, kind, num = gh:match("github%.com/([%w%-_.]+/[%w%-_.]+)/(%a+)/(%d+)")
	if kind == "issues" or kind == "pull" then
		return string.format("%s/%s/%s/%s", BEGHU, repo, kind, num)
	end
end

-- "#1234" -> beghu.dev URL in the current repo, else nil.
local function beghu_of_ref(ref)
	local repo = current_repo()
	if repo then
		return string.format("%s/%s/issues/%s", BEGHU, repo, ref:match("%d+"))
	end
end

-- GitHub issue/PR URL or #1234 under cursor -> beghu.dev URL, else nil.
local function beghu_url_under_cursor()
	local line = vim.api.nvim_get_current_line()
	local col = vim.api.nvim_win_get_cursor(0)[2] + 1

	local gh = match_at_cursor(line, col, GH_URL)
	local url = gh and beghu_of_github(gh)
	if url then
		return url
	end

	local ref = match_at_cursor(line, col, "#%d+")
	return ref and beghu_of_ref(ref)
end

vim.keymap.set("n", "gx", function()
	local url = beghu_url_under_cursor()
	if url then
		vim.ui.open(url)
	else
		require("url-open").open_url_under_cursor()
	end
end, { desc = "Open URL (GitHub issues/PRs and #123 via beghu)" })

-- Visual gx: a selected GitHub issue/PR URL, "#1234" or "1234" goes to beghu; anything else
-- opens as-is, like the built-in visual gx.
vim.keymap.set("x", "gx", function()
	local text = vim.trim(table.concat(vim.fn.getregion(vim.fn.getpos("v"), vim.fn.getpos("."), { type = vim.fn.mode() }), "\n"))
	vim.api.nvim_feedkeys(vim.keycode("<Esc>"), "nx", false)
	local url
	if text:match("^#?%d+$") then
		url = beghu_of_ref(text)
		if not url then
			return vim.notify("gx: no GitHub repo for " .. text, vim.log.levels.WARN)
		end
	elseif text:match("^" .. GH_URL) then
		url = beghu_of_github(text)
	end
	vim.ui.open(url or text)
end, { desc = "Open selection (GitHub issues/PRs and #123 via beghu)" })
