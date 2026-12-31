vim.filetype.add({ extension = { s = "asm68k", i = "asm68k", asm = "asm68k" } })

-- Source-level debugging with uae-dap (npm i -g uae-dap), which runs its own
-- patched FS-UAE with a GDB server. config-local only loads this file from
-- the project root, so the working directory is the project.
local root = vim.fn.getcwd()
local ok_dap, dap = pcall(require, "dap")

-- The game's name (and its executable's), from GAME_NAME in the Makefile
local function exe_name()
	local out = vim.fn.system({ "make", "-s", "--no-print-directory", "-C", root, "exe-name" })
	if vim.v.shell_error ~= 0 then
		return nil
	end
	return vim.trim(out)
end

-- The game's debug build: out/<game>/debug
local function debug_dir()
	return root .. "/out/" .. exe_name() .. "/debug"
end

if ok_dap then
	dap.adapters.asm68k = {
		type = "executable",
		command = "uae-dap",
		options = { initialize_timeout_sec = 20 },
	}
	dap.configurations.asm68k = {
		{
			name = "Debug (floppy, A500)",
			type = "asm68k",
			request = "launch",
			-- build out/<game>/debug (line debug info) before every launch
			program = function()
				local out = vim.fn.system({ "make", "-C", root, "debug" })
				if vim.v.shell_error ~= 0 then
					vim.notify(out, vim.log.levels.ERROR)
					return dap.ABORT
				end
				return debug_dir() .. "/" .. exe_name()
			end,
			-- the GDB server waits until a program run under this name starts
			-- (cli_CommandName), so it must match what startup-sequence types:
			-- GAME_NAME. uae-dap's default, "SYS:" .. program name, never matches
			-- and the session hangs
			remoteProgram = function()
				return exe_name()
			end,
			stopOnEntry = true,
			emulatorType = "fs-uae",
			-- passing an .adf stops uae-dap mounting a hard drive. nvim-dap
			-- calls functions in a configuration when a session starts
			emulatorArgs = {
				"--amiga_model=A500",
				"--kickstart_file=" .. root .. "/amiga/roms/kick13.rom",
				function()
					return "--floppy_drive_0=" .. debug_dir() .. "/disk1.adf"
				end,
				"--joystick_port_1=keyboard",
				"--automatic_input_grab=0",
			},
		},
	}
end

local function m68k_buffer(buf)
	-- Neovim has no ftplugin for asm68k (asm.vim sets this for "asm"), so gcc
	-- would find commentstring empty
	vim.bo[buf].commentstring = "; %s"

	-- Tab inserts spaces to the next multiple of 8, the source's columns.
	-- Runs after tabset's FileType autocmd, so it overrides its width of 2
	vim.bo[buf].expandtab = true
	vim.bo[buf].tabstop = 8
	vim.bo[buf].shiftwidth = 8
	vim.bo[buf].softtabstop = 8

	-- m68k-lsp-server reports labels as "field" and macros as "function"
	vim.keymap.set("n", "<leader>sf", function()
		require("telescope.builtin").lsp_document_symbols({ symbols = { "function", "field" } })
	end, { buffer = buf, desc = "Labels and macros" })

	if ok_dap then
		local map = function(lhs, fn, desc)
			vim.keymap.set("n", lhs, fn, { buffer = buf, desc = desc })
		end
		map("<F5>", dap.continue, "Debug: start / continue")
		map("<S-F5>", dap.terminate, "Debug: stop")
		map("<F9>", dap.toggle_breakpoint, "Debug: toggle breakpoint")
		map("<F10>", dap.step_over, "Debug: step over")
		map("<F11>", dap.step_into, "Debug: step into")
		map("<leader>dr", dap.repl.toggle, "Debug: REPL")
	end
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
