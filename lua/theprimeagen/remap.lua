vim.g.mapleader = " "
vim.keymap.set("n", "<leader>pv", vim.cmd.Ex)

-- move shit
vim.keymap.set("v", "J", ":m '>+1<CR>gv=gv")
vim.keymap.set("v", "K", ":m '<-2<CR>gv=gv")

vim.keymap.set("n", "J", "mzJ`z")
vim.keymap.set("n", "<C-d>", "<C-d>zz")
vim.keymap.set("n", "<C-u>", "<C-u>zz")
vim.keymap.set("n", "n", "nzzzv")
vim.keymap.set("n", "N", "Nzzzv")
vim.keymap.set("n", "<leader>zig", "<cmd>LspRestart<cr>")

-- cuz cba making : on a finnish keyboard
vim.keymap.set("n", "<enter>", ":")

vim.keymap.set({ "n", "i" }, "<F1>", "<nop>")
-- worst places?
vim.keymap.set("n", "q", "<nop>")
vim.keymap.set("n", "Q", "<nop>")


vim.keymap.set("n", "<leader>r", ":normal! qm<CR>")
vim.keymap.set("n", "M", "@m")

-- greatest remap ever
vim.keymap.set("x", "p", '"_dP', { noremap = true, silent = true })


-- next greatest remap ever : asbjornHaland
vim.keymap.set({ "n", "v" }, "<leader>y", [["+y]])
vim.keymap.set("n", "<leader>Y", [["+Y]])

--
--vim.keymap.set({ "n", "v" }, "<leader>d", [["_d]])
--vim.keymap.set({ "n", "v" }, "<del>", [["_x]])


vim.keymap.set("n", "<C-k>", "<cmd>cnext<CR>zz")
vim.keymap.set("n", "<C-j>", "<cmd>cprev<CR>zz")
vim.keymap.set("n", "<leader>k", "<cmd>lnext<CR>zz")
vim.keymap.set("n", "<leader>j", "<cmd>lprev<CR>zz")

vim.keymap.set("n", "<leader>s", [[:%s/\<<C-r><C-w>\>/<C-r><C-w>/gI<Left><Left><Left>]])
vim.keymap.set("n", "<leader>x", "<cmd>!chmod +x %<CR>", { silent = true })

-- toggle wordwrapping
vim.keymap.set("n", "<leader>ww", function()
  vim.opt.wrap = not vim.opt.wrap:get()
end)

vim.keymap.set(
    "n",
    "<leader>ee",
    "oif err != nil {<CR>}<Esc>Oreturn err<Esc>"
)

vim.keymap.set("n", "<leader>mr", "<cmd>CellularAutomaton make_it_rain<CR>");

vim.api.nvim_create_user_command("Bda", function()
  vim.cmd("%bd")
end, { desc = "Delete all buffers" })

vim.api.nvim_create_user_command("CopySql", function(opts)
  local lines = vim.api.nvim_buf_get_lines(0, opts.line1 - 1, opts.line2, false)
  local kept = vim.tbl_filter(function(l) return not l:match("^%s*%-%-") end, lines)
  vim.fn.setreg("+", table.concat(kept, "\n"))
  vim.notify(("copied %d lines, dropped %d comment lines"):format(#kept, #lines - #kept))
end, { range = "%", desc = "Copy the buffer or range to the clipboard without -- comment lines" })
