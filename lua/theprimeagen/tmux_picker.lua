local M = {}

-- Every destructive action logs before acting. Sessions have been vanishing with their
-- worktrees and amux state left intact -- the signature of a raw kill-session rather than
-- amux rm -- and post-hoc evidence could not identify the caller. With this, a session
-- that dies WITHOUT a matching line here was killed by something outside this picker.
local EVENT_LOG = vim.fn.expand('~/.local/state/amux/session-events.log')
local function log_action(action, name)
    local line = string.format('%s picker:%s session=%s\n', os.date('%Y-%m-%dT%H:%M:%S'), action, name)
    local fh = io.open(EVENT_LOG, 'a')
    if fh then fh:write(line); fh:close() end
end

-- amux rm explains a refusal on stderr; show that rather than guessing the cause
local function rm_failure(lines, code)
    local msg = vim.trim(table.concat(lines or {}, '\n'))
    if msg == '' then msg = 'amux rm failed (exit ' .. code .. ')' end
    return msg
end

local ROLE_HL = {
    B = { name = 'AmuxRoleBase', fg = '#569fba' },
    T = { name = 'AmuxRoleTask', fg = '#8fbf7f' },
    R = { name = 'AmuxRoleReview', fg = '#f6c177' },
    S = { name = 'AmuxRoleSupport', fg = '#9ccfd8' },
    P = { name = 'AmuxRolePrivate', fg = '#c4a7e7' },
    M = { name = 'AmuxRoleMisc', fg = '#6e6a86' },
}
local UNTAGGED_HL = 'AmuxRoleMisc'
local ROLE_LETTER = { base = 'B', task = 'T', review = 'R', support = 'S', private = 'P', misc = 'M' }
local STATE_DIR = (os.getenv('XDG_STATE_HOME') or vim.fn.expand('~/.local/state')) .. '/amux'

-- set on open so a later :colorscheme does not wipe them
local function define_highlights()
    for _, def in pairs(ROLE_HL) do
        vim.api.nvim_set_hl(0, def.name, { fg = def.fg })
    end
end

-- the @role option dies with the tmux server, the state file does not
local function role_from_state(name)
    local fh = io.open(STATE_DIR .. '/' .. name:gsub('/', '-') .. '/role', 'r')
    if not fh then return '' end
    local text = fh:read('*l') or ''
    fh:close()
    return ROLE_LETTER[vim.trim(text)] or ''
end

-- session names can contain '|', so the role is split off the last one
local function list_sessions()
    local out = {}
    for _, line in ipairs(vim.fn.systemlist('tmux list-sessions -F "#{session_id}|#S|#{@role}" 2>/dev/null')) do
        local sid, name, role = line:match('^([^|]*)|(.*)|([^|]*)$')
        if name then
            if role == '' then
                role = role_from_state(name)
                if role ~= '' then
                    vim.fn.system({ 'tmux', 'set-option', '-t', name .. ':', '@role', role })
                end
            end
            table.insert(out, { name = name, role = role, sid = sid })
        end
    end
    return out
end

local function session_finder(sessions)
    return require('telescope.finders').new_table({
        results = sessions,
        entry_maker = function(s)
            local def = ROLE_HL[s.role]
            local tag = def and ('[' .. s.role .. ']') or ' · '
            local hl = def and def.name or UNTAGGED_HL
            return {
                value = s.name,
                sid = s.sid,
                ordinal = s.name,
                display = function()
                    return tag .. ' ' .. s.name, { { { 0, #tag }, hl } }
                end,
            }
        end,
    })
end

M.sessions = function()
    define_highlights()
    local actions = require('telescope.actions')
    local state = require('telescope.actions.state')
    local pickers = require('telescope.pickers')
    local conf = require('telescope.config').values
    local previewers = require('telescope.previewers')

    -- a read-only attach is a live view of the session, which is what the
    -- telescope-tmux extension used; session_id dodges dotted-name parsing
    local previewer = previewers.new_termopen_previewer({
        get_command = function(entry)
            return { 'tmux', 'attach-session', '-t', entry.sid, '-r' }
        end,
    })

    local function refresh(prompt_bufnr)
        local picker = state.get_current_picker(prompt_bufnr)
        picker:refresh(session_finder(list_sessions()), { reset_prompt = false })
    end

    local sessions = list_sessions()
    local sessions_list = {}
    for _, s in ipairs(sessions) do table.insert(sessions_list, s.name) end
    local current_session = vim.trim(vim.fn.system('tmux display-message -p "#S"'))
    -- the switch has to target the outer client, not this popup
    local current_client = vim.trim(vim.fn.system('tmux display-message -p "#{client_tty}"'))

    local function switch_away_if_current(name)
        if current_session ~= name then return end
        -- explicit target: relative -n/-p is unreliable from inside a display-popup
        for _, s in ipairs(sessions_list) do
            if s ~= name then
                -- trailing colon: tmux reads '.' in a target as window.pane, so a dotted session
                -- name (release branches like v5.24) is otherwise unreachable
                vim.fn.system('tmux switch-client -t ' .. vim.fn.shellescape(s .. ':'))
                return
            end
        end
    end

    -- default-select the currently-attached session
    local default_index
    for i, s in ipairs(sessions_list) do
        if s == current_session then default_index = i break end
    end

    pickers.new({
        layout_strategy = 'horizontal',
        -- names get a third, the live preview the rest
        layout_config = { preview_width = 0.67, width = { padding = 0 }, height = { padding = 0 } },
    }, {
        prompt_title = 'Tmux sessions',
        finder = session_finder(sessions),
        sorter = conf.generic_sorter({}),
        previewer = previewer,
        default_selection_index = default_index,
        attach_mappings = function(prompt_bufnr, map)
            -- the popup lives as long as nvim does, so any way the prompt closes ends nvim
            vim.api.nvim_create_autocmd('BufWipeout', {
                buffer = prompt_bufnr,
                once = true,
                callback = function() vim.schedule(function() vim.cmd('qa!') end) end,
            })

            -- Enter switches with a trailing colon: a bare name like v5.24 is parsed by tmux
            -- as window.pane and cannot be reached
            actions.select_default:replace(function()
                local name = state.get_selected_entry().value
                vim.cmd(string.format('silent !tmux switch-client -t %s -c %s',
                    vim.fn.shellescape(name .. ':'), vim.fn.shellescape(current_client)))
                actions.close(prompt_bufnr)
            end)

            -- M-d: smart teardown, keep picker open, refresh when done
            map({ 'i', 'n' }, '<M-d>', function()
                local name = state.get_selected_entry().value
                log_action('M-d amux-rm', name)
                switch_away_if_current(name)
                local err = {}
                vim.fn.jobstart({ 'bash', '-lc', 'amux rm ' .. vim.fn.shellescape(name) }, {
                    stderr_buffered = true,
                    on_stderr = function(_, data) err = data end,
                    on_exit = function(_, code)
                        vim.schedule(function()
                            if code ~= 0 then
                                vim.notify(rm_failure(err, code), vim.log.levels.WARN)
                            end
                            refresh(prompt_bufnr)
                        end)
                    end,
                })
            end)

            -- M-D (shift): forced teardown. This is the escape hatch for the case that
            -- used to strand worktrees: M-d refuses on a dirty/unpushed tree, you reach
            -- for M-x (raw kill, no cleanup), and once the session is gone the worktrees
            -- can no longer be torn down by name. M-D cleans up properly instead.
            map({ 'i', 'n' }, '<M-D>', function()
                local name = state.get_selected_entry().value
                local ok = string.lower(vim.fn.input("FORCE delete '" .. name .. "'? uncommitted/unpushed work is lost. [y/N] "))
                if ok ~= 'y' then return end
                log_action('M-D amux-rm-force', name)
                switch_away_if_current(name)
                local err = {}
                vim.fn.jobstart({ 'bash', '-lc', 'amux rm ' .. vim.fn.shellescape(name) .. ' --force' }, {
                    stderr_buffered = true,
                    on_stderr = function(_, data) err = data end,
                    on_exit = function(_, code)
                        vim.schedule(function()
                            if code ~= 0 then
                                vim.notify(rm_failure(err, code), vim.log.levels.ERROR)
                            end
                            refresh(prompt_bufnr)
                        end)
                    end,
                })
            end)

            -- M-x: vanilla kill, keep picker open.
            -- Leaves worktrees behind by design — prefer M-d / M-D for dev sessions.
            map({ 'i', 'n' }, '<M-x>', function()
                local name = state.get_selected_entry().value
                -- explicit 'y' only. This used to accept a bare Enter, which made an
                -- accidental keystroke enough to destroy a session and orphan its
                -- worktrees -- the leading candidate for the disappearances.
                local ok = string.lower(vim.fn.input("RAW kill '" .. name .. "'? worktrees are NOT cleaned up. [y/N] "))
                if ok ~= 'y' then return end
                log_action('M-x raw-kill-session', name)
                switch_away_if_current(name)
                vim.fn.system('tmux kill-session -t ' .. vim.fn.shellescape(name .. ':'))
                refresh(prompt_bufnr)
            end)

            return true
        end,
    }):find()
end

return M
