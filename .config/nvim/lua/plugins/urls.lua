vim.pack.add({ { src = "https://github.com/sontungexpt/url-open" } })

require("url-open").setup({})

local BEGHU = "https://beghu.dev"
local DEFAULT_REPO = "AdvanGrid/advangrid"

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

-- GitHub issue/PR URL or #1234 under cursor -> beghu.dev URL, else nil.
local function beghu_url_under_cursor()
	local line = vim.api.nvim_get_current_line()
	local col = vim.api.nvim_win_get_cursor(0)[2] + 1

	local gh = match_at_cursor(line, col, "https?://github%.com/[%w%-_.]+/[%w%-_.]+/[%a]+/%d+")
	if gh then
		local repo, kind, num = gh:match("github%.com/([%w%-_.]+/[%w%-_.]+)/(%a+)/(%d+)")
		if kind == "issues" or kind == "pull" then
			return string.format("%s/%s/%s/%s", BEGHU, repo, kind, num)
		end
	end

	local ref = match_at_cursor(line, col, "#%d+")
	if ref then
		return string.format("%s/%s/issues/%s", BEGHU, DEFAULT_REPO, ref:sub(2))
	end
end

vim.keymap.set("n", "gx", function()
	local url = beghu_url_under_cursor()
	if url then
		vim.ui.open(url)
	else
		vim.cmd("URLOpenUnderCursor")
	end
end, { desc = "Open URL (GitHub issues/PRs and #123 via beghu)" })
