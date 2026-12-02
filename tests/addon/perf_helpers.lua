-- Shared measuring helpers for the performance tests (GF-TEST-M, GF-TEST-N).
-- Load with: local Perf = dofile((GF_ROOT or ".") .. "/tests/addon/perf_helpers.lua")
--
-- Why: os.clock on the CI runner is slower and noisier than here, and a
-- garbage-collection step left over from a big setup can land inside a timed
-- loop (GF-TEST-M: 3-4 GC steps in 20 scans at 300 records, 5.1-5.9 ms on CI
-- against 0.3-0.8 ms here). So the main checks count work instead: Lua VM
-- instructions (debug.sethook count hook, the same on every machine with the
-- same Lua) and calls (spies). The wall clock stays only as a loose backstop,
-- measured with GC collected and stopped, fastest of several batches.
local Perf = {}

Perf.HOOK_STEP = 100 -- the hook fires every HOOK_STEP VM instructions

-- Lua VM instructions fn() runs (to HOOK_STEP), and what fn returned.
-- Instructions inside C functions (table.sort itself, string ops) are not
-- counted; Lua callbacks they call are.
function Perf.instructions(fn, ...)
    local ticks = 0
    debug.sethook(function() ticks = ticks + 1 end, "", Perf.HOOK_STEP)
    local ok, a, b = pcall(fn, ...)
    debug.sethook()
    if not ok then error(a, 0) end
    return ticks * Perf.HOOK_STEP, a, b
end

-- Instructions per segment while fn() runs: segment() is read every HOOK_STEP
-- instructions and the ticks are added to that segment (e.g. the number of
-- the index frame being built). Returns { [segment] = instructions }.
function Perf.instructionsBy(segment, fn, ...)
    local by = {}
    debug.sethook(function()
        local s = segment()
        by[s] = (by[s] or 0) + Perf.HOOK_STEP
    end, "", Perf.HOOK_STEP)
    local ok, err = pcall(fn, ...)
    debug.sethook()
    if not ok then error(err, 0) end
    return by
end

-- Milliseconds per call of fn: GC collected and stopped, the fastest of
-- `batches` batches of `per` calls each.
function Perf.bestMs(fn, batches, per)
    batches, per = batches or 5, per or 4
    collectgarbage("collect"); collectgarbage("stop")
    local best = math.huge
    local ok, err = pcall(function()
        for _ = 1, batches do
            local c = os.clock()
            for _ = 1, per do fn() end
            best = math.min(best, (os.clock() - c) * 1000 / per)
        end
    end)
    collectgarbage("restart")
    if not ok then error(err, 0) end
    return best
end

-- What one notifyScan with nothing new costs (GF-014-04, GF-014-05). mod is
-- ns.Orders or ns.Adventure, n the number of records, rounds the scans.
--   pushed    what the rounds pushed (0 expected)
--   spy       { view, events, push }: views rebuilt, notifyEvents calls,
--             Notify.push calls in the rounds (0, n * rounds, 0 expected)
--   perRecord VM instructions per record per scan
--   ms        wall clock per scan (Perf.bestMs)
function Perf.idleCost(ns, mod, n, rounds)
    mod.notifyScan() -- what is new goes now; the rounds below find nothing new
    local spy = { view = 0, events = 0, push = 0 }
    local view, events, push = mod.view, mod.notifyEvents, ns.Notify.push
    mod.view = function(...) spy.view = spy.view + 1; return view(...) end
    mod.notifyEvents = function(...) spy.events = spy.events + 1; return events(...) end
    ns.Notify.push = function(...) spy.push = spy.push + 1; return push(...) end
    local pushed = 0
    local ok, err = pcall(function() for _ = 1, rounds do pushed = pushed + mod.notifyScan() end end)
    mod.view, mod.notifyEvents, ns.Notify.push = view, events, push
    if not ok then error(err, 0) end
    local instr = Perf.instructions(function() for _ = 1, rounds do mod.notifyScan() end end)
    return { pushed = pushed, spy = spy, perRecord = instr / rounds / n, ms = Perf.bestMs(mod.notifyScan, 5, 4) }
end

return Perf
