vim.filetype.add({ extension = { s = "asm68k", i = "asm68k", asm = "asm68k" } })

local function m68k_buffer(buf)
	-- m68k-lsp-server reports labels as "field" and macros as "function"
	vim.keymap.set("n", "<leader>sf", function()
		require("telescope.builtin").lsp_document_symbols({ symbols = { "function", "field" } })
	end, { buffer = buf, desc = "Labels and macros" })
end

-- buffers opened later
vim.api.nvim_create_autocmd("FileType", {
	pattern = "asm68k",
	callback = function(ev)
		m68k_buffer(ev.buf)
	end,
})

-- buffers opened before this file ran were already detected as "asm"
for _, b in ipairs(vim.api.nvim_list_bufs()) do
	if vim.bo[b].filetype == "asm" then
		vim.bo[b].filetype = "asm68k" -- fires the FileType autocmd above
	end
end
