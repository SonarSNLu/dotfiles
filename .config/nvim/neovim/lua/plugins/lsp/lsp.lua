local cmp_nvim_lsp = require("cmp_nvim_lsp")

-- Setup global capabilities natively
vim.lsp.config("*", {
	capabilities = cmp_nvim_lsp.default_capabilities(),
})

-- Define list of standard servers using their native internal names
local servers = {
	"ts_ls",
	"html",
	"cssls",
	"tailwindcss",
	"jsonls",
	"svelte",
	"graphql",
	"emmet_ls",
	"prismals",
	"pyright",
	"r_language_server",
	"dockerls",
	"yamlls",
	"postgres_lsp",
	"sqlls",
	"clangd",
	"eslint",
	"rust_analyzer",
}

-- Automatically loop and enable them safely
for _, server in ipairs(servers) do
	vim.lsp.enable(server)
end

-- Native configuration for R system
vim.lsp.config("r_language_server", {
	cmd = { "R", "--no-echo", "-e", "languageserver::run()" },
})

-- Native configuration for lua_ls with single root search block
vim.lsp.config("lua_ls", {
	single_file_support = false,
	root_dir = function(fname)
		-- Fixed duplicate string error inside standard array
		local root = vim.fs.root(fname, { ".luarc.json", ".luarc.jsonc", ".git" })
		if root then
			if root == vim.env.HOME or root == "/mnt/c/Users/4lyto" then
				return nil
			end
			return root
		end
		return nil
	end,
})
vim.lsp.enable("lua_ls")
