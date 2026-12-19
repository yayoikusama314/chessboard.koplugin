-- What is kept with each book: its games, the one on the board, the side at the bottom, and
-- whether the window is open, minimized or closed. A plain table, to save with the settings of the
-- book and to read back.
local State = {}

State.VERSION = 1

-- The state of a layout and a session, to save.
function State.of(layout, session)
    return {
        version = State.VERSION,
        session = session:serialize(),
        window = layout:isOpen() and layout:mode() or nil,
    }
end

-- Takes up on a new session the state of a table of State.of; nil (nothing saved yet) leaves it as
-- it is. -> true, how the window was (Layout:reopen takes it) | nil, warning when the table is not
-- understood.
function State.apply(state, session)
    if state == nil then
        return true
    end
    if type(state) ~= "table" or state.version ~= State.VERSION
            or type(state.session) ~= "table" then
        return nil, "state of the book not understood: "
            .. tostring(type(state) == "table" and state.version or state)
    end
    session:restore(state.session)
    return true, state.window
end

return State
