-- nthn_lib/server/budget.lua
-- NthnBudget(name, budgetMs, everyMs, fn)
--   Calls fn(src) for every online player about once per `everyMs`, but never spends more than
--   `budgetMs` of one server tick on it (measured with os.nanotime). Players not reached in a tick are
--   continued in the next tick (round robin), so 10 or 500 players cost the same per tick - with many
--   players each one is simply visited a little less often.
--   Needs @nthn_lib/server/players.lua loaded first.
--   Returns a handle: handle.stats() -> { calls, ms, worstMs, budgetHits }, handle.stop()

function NthnBudget(name, budgetMs, everyMs, fn)
  local nano = os.nanotime
  local due = {}       -- src -> next time
  local cursor = 1
  local running = true
  local st = { calls = 0, ns = 0, worst = 0, hits = 0 }

  CreateThread(function()
    while running do
      Wait(0)
      local list = NthnPlayers.list
      local count = #list
      if count > 0 then
        local now = GetGameTimer()
        local t0 = nano()
        local limit = budgetMs * 1e6
        for _ = 1, count do
          if cursor > count then cursor = 1 end
          local src = list[cursor]
          cursor = cursor + 1
          if now >= (due[src] or 0) then
            due[src] = now + everyMs
            local ok, err = pcall(fn, src)
            if not ok then print(("^1[%s] budget task error: %s^7"):format(name, tostring(err))) end
            st.calls = st.calls + 1
            if nano() - t0 >= limit then st.hits = st.hits + 1 break end
          end
        end
        local used = nano() - t0
        st.ns = st.ns + used
        if used > st.worst then st.worst = used end
      end
    end
  end)

  AddEventHandler("playerDropped", function() due[tonumber(source)] = nil end)

  return {
    stats = function()
      local r = { calls = st.calls, ms = st.ns / 1e6, worstMs = st.worst / 1e6, budgetHits = st.hits }
      st = { calls = 0, ns = 0, worst = 0, hits = 0 }
      return r
    end,
    stop = function() running = false end,
  }
end
