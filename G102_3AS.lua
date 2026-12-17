-- 罗技 G102 | 女皇 3AS 双侧键
-- 4  长 E → Q → 两组 3AS → 3AE1 → 3AE2 → 两组 3AS → 3A    12.925 秒
-- 5  长 E → 3A → Q → 两组 3AS → 3AE1 → 3AE2 → 3AS → 3A    12.635 秒
-- 两套都是 21 次普攻。5 将一组 3A 提前到 Q 前，少一次右键冲刺。
-- 3A 固定为 225 / 420 / 410 ms。此前每击缩短 5 ms 时出现过第三击丢失。
-- 侧键 5 运行 e3aq，侧键 4 运行 eq3a。两键共用下方模式。
-- 如需对调两键，只交换下行的两个名称。每次只启用一份脚本。
local BINDINGS = { [5] = "e3aq", [4] = "eq3a" }

-- "hold"   按住运行，松开停止。
-- "toggle" 按一次启动，再按同一侧键停止。
-- 两种模式都只执行一遍。中断后再启动，从第 1 步开始。
local TRIGGER_MODE = "hold"

-- toggle 模式松开确认时间（毫秒）。0 可识别快速再次按下。
local TOGGLE_RELEASE_STABLE_MS = 0

-- 启动时等待侧键状态同步的上限（毫秒）。
local TRIGGER_SYNC_TIMEOUT_MS = 50

-- ========================================================================

local combos = {
    e3aq = {"longE", "3A", "Q", "3AS", "3AS", "3AE1", "3AE2", "3AS", "3A"},
    eq3a = {"longE", "Q", "3AS", "3AS", "3AE1", "3AE2", "3AS", "3AS", "3A"},
}

-- 每项为 {动作, 动作后等待毫秒数}。+ 表示按下，- 表示松开。
-- LMB 为左键单击，RMB 为右键单击。3AS 用右键冲刺。
-- A = 普攻，S = 右键冲刺。longE 按住 E 310 ms，松开再等 610 ms。
-- 3AE1 和 3AE2 均为三击接一次 E。700 / 750 是点击 E 后的等待。
local parts = {
    ["longE"] = {{"+e", 310}, {"-e", 610}},
    ["Q"] = {{"q", 2010}},
    ["3A"] = {{"LMB", 225}, {"LMB", 420}, {"LMB", 410}},
    ["3AS"] = {{"LMB", 225}, {"LMB", 420}, {"LMB", 410}, {"RMB", 290}},
    ["3AE1"] = {{"LMB", 225}, {"LMB", 420}, {"LMB", 410}, {"e", 700}},
    ["3AE2"] = {{"LMB", 225}, {"LMB", 420}, {"LMB", 410}, {"e", 750}},
}


-- 在加载时把组件展开成单步动作，组件之间不插入等待。
local function expand(combo)
    local result = {}
    for i = 1, #combo do
        local part = parts[combo[i]]
        for j = 1, #part do result[#result + 1] = part[j] end
    end
    return result
end
local sequences = {e3aq = expand(combos.e3aq), eq3a = expand(combos.eq3a)}
local running = false
local currentStep = 0
local heldKey = nil
local POLL_MS = 5

-- 停止、正常结束、捕获异常或配置停用时，释放脚本尚未松开的键。
local function releaseHeldInputs()
    if heldKey then
        ReleaseKey(heldKey)
        heldKey = nil
    end
end

local function sendAction(action)
    if action == "LMB" then
        PressAndReleaseMouseButton(1)
    elseif action == "RMB" then
        PressAndReleaseMouseButton(3)
    elseif action == "+e" then
        heldKey = "e"
        PressKey(heldKey)
    elseif action == "-e" then
        releaseHeldInputs()
    else
        PressAndReleaseKey(action)
    end
end

-- 侧键事件与物理键状态可能有短暂时间差，最多等 50 ms 确认启动。
local function syncButton(button)
    local start = GetRunningTime()
    while not IsMouseButtonPressed(button) do
        if GetRunningTime() - start >= TRIGGER_SYNC_TIMEOUT_MS then
            return false
        end
        Sleep(1)
    end
    return true
end

local function runOnce(button, steps)
    local armed = false
    local releasedAt = nil

    -- 在每个动作前和等待期间读取侧键，长按启动键不会被当成第二次按下。
    local function shouldStop(now)
        local down = IsMouseButtonPressed(button)
        if TRIGGER_MODE == "hold" then return not down end
        if armed then return down end
        if down then
            releasedAt = nil
        else
            releasedAt = releasedAt or now
            if now - releasedAt >= TOGGLE_RELEASE_STABLE_MS then
                armed = true
            end
        end
        return false
    end

    -- 每次 WAITMS 从上一个动作发出后单独计时，不用前一步的耗时抵扣。
    -- 分段等待只用于检查侧键。原宏中连续的动作之间不调用 Sleep。
    for i = 1, #steps do
        if shouldStop(GetRunningTime()) then return false end
        currentStep = i
        sendAction(steps[i][1])
        local ms = steps[i][2]
        if ms > 0 then
            local start = GetRunningTime()
            while true do
                local now = GetRunningTime()
                if shouldStop(now) then return false end
                local remaining = ms - (now - start)
                if remaining <= 0 then break end
                Sleep(remaining < POLL_MS and remaining or POLL_MS)
            end
        end
    end
    return true
end

-- 只响应绑定的侧键。运行中由 runOnce 检查原启动键，不并行执行两套。
function OnEvent(event, arg)
    if event == "PROFILE_DEACTIVATED" then
        releaseHeldInputs()
        return
    end
    if event == "PROFILE_ACTIVATED" then
        OutputLogMessage("[女皇 3AS] 5 = %s, 4 = %s, %s\n", BINDINGS[5], BINDINGS[4], TRIGGER_MODE)
        return
    end
    if running or event ~= "MOUSE_BUTTON_PRESSED" then return end
    local name = BINDINGS[arg]
    if not name then return end
    if TRIGGER_MODE ~= "hold" and TRIGGER_MODE ~= "toggle" then
        OutputLogMessage("[女皇 3AS] TRIGGER_MODE 只能填写 hold 或 toggle。\n")
        return
    end
    if not syncButton(arg) then return end

    running = true
    currentStep = 0
    OutputLogMessage("[3AS %s] 侧键 %d 启动。\n", name, arg)
    local started = GetRunningTime()
    local ok, completed
    if pcall then
        ok, completed = pcall(runOnce, arg, sequences[name])
    else
        ok, completed = true, runOnce(arg, sequences[name])
    end
    releaseHeldInputs()
    if not ok then
        OutputLogMessage("[3AS %s] 第 %d 步出错，%s\n", name, currentStep, tostring(completed))
    elseif completed then
        OutputLogMessage("[3AS %s] 完成，脚本耗时 %d ms。\n", name, GetRunningTime() - started)
    else
        OutputLogMessage("[3AS %s] 第 %d 步停止。\n", name, currentStep)
        if TRIGGER_MODE == "toggle" then
            while IsMouseButtonPressed(arg) do Sleep(POLL_MS) end
        end
    end
    running = false
end
