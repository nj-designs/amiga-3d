vim.filetype.add({ extension = { s = "asm68k", i = "asm68k", asm = "asm68k" } })

-- buffers opened before this file ran were already detected as "asm"
for _, b in ipairs(vim.api.nvim_list_bufs()) do
	if vim.bo[b].filetype == "asm" then
		vim.bo[b].filetype = "asm68k"
	end
end
