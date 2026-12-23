-- 1. Initialize core Mason package manager first
require("mason").setup({
	ui = {
		icons = {
			package_installed = "✓",
			package_pending = "➜",
			package_uninstalled = "✗",
		},
	},
})

-- 2. Initialize LSP Servers via mason-lspconfig
require("mason-lspconfig").setup({
	ensure_installed = {
		"ts_ls",
		"html",
		"cssls",
		"tailwindcss",
		"jsonls",
		"svelte",
		"lua_ls",
		"graphql",
		"emmet_ls",
		"prismals",
		"pyright",
		"dockerls",
		"yamlls",
		"postgres_lsp",
		"sqlls",
		"clangd",
		"eslint",
		"rust_analyzer",
	},
})

-- 3. Initialize formatters and linters via mason-tool-installer
require("mason-tool-installer").setup({
	-- Automatically downloads your listed tools immediately on startup
	auto_install = true,
	ensure_installed = {
		"stylua", -- lua formatter
		"isort", -- python formatter
		"black", -- python formatter
		"pylint",
		"texlab",
		"sql-formatter", -- SQL formatter
		"sqlfmt", -- SQL linter & formatter
		"air", -- R code formatter but better
		"clang-format", -- C/C++ formatter
		"cpplint", -- C++ linter
		"actionlint", -- yaml and git
	},
})
