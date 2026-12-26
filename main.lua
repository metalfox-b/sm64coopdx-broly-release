-- name: [CS] Broly (LSSJ) 1.1.0
-- author: Super64app
-- description: The Legendary Super Saiyan by Super64app. Requires Character Select.\n\nB: Rush Combo\nRun + B: Lariat (Hold to Charge)\nB Near Someone Small: Head Grab\nB While Carrying: Hurl\nY: Ki Blast (Hold for the Giant Ball)\nX: Power Up\nA in the Air: Fly\nFlying: A Up, Z Down, B Ram, X Drop\nZ in the Air: Slam\nD-Pad Up: Taunt
-- category: cs

if not _G.charSelectExists then
    djui_popup_create("Enable Character Select to play as Broly.", 5)
    return
end

local MOD_NAME = get_active_mod().name
local MODELS = {
    smlua_model_util_get_id("broly_geo"),
    smlua_model_util_get_id("broly_2p_geo"),
    smlua_model_util_get_id("broly_dmg_geo"),
}
BROLY_MODELS = MODELS
-- How far each action carries him beside Mario. His legs are three times as long.
-- He leaves the ground harder and drops harder than Mario, or a body this size would seem to float.
local GROUND_SPEED, AIR_SPEED, JUMP, WEIGHT = 2.1, 1.75, 1.53, 0.5
local TALL, CHEST = 430, 260
local FILL, FADE = 60, 1800                         -- ki: frames of powering up that fill it, and frames it then takes to run out

local charNum = nil
local S = {}
for i = 0, MAX_PLAYERS - 1 do
    -- What a move sets on its first tick has to be here too: another player's machine may only see it from the second.
    S[i] = { jolt = 0, stride = 1.1, struck = {}, carry = 26, load = 0, waited = 0, ram = 0, down = 0, pitch = 0, bank = 0, charge = 0, surge = 0, cooldown = 0, aura = nil, orb = nil, door = 0, hidden = false, slam = false }
end
local lines, flash, shock, shock_at = 0, 0, 0, nil

local function is_broly(m)
    return charNum ~= nil and _G.charSelect.character_get_current_number(m.playerIndex) == charNum
end

local function s16(x) return (math.floor(x) + 32768) % 65536 - 32768 end

-- A point in his own space (left, up, forward) out in the world.
local function from_body(m, x, y, z)
    local s, c = sins(m.faceAngle.y), coss(m.faceAngle.y)
    return m.pos.x + x * c + z * s, m.pos.y + y, m.pos.z + z * c - x * s
end

------------------------------------------------------------------------------------------------------------------------
-- Sound: Tenkaichi 3's own battle effects
------------------------------------------------------------------------------------------------------------------------

local SFX = {}
for _, n in ipairs({ "teleport", "explode", "blast", "fire", "charge", "hit1", "hit2", "hit_heavy", "swing1", "swing2", "swing_heavy", "slam", "leap", "burst" }) do
    SFX[n] = audio_sample_load("broly_" .. n .. ".mp3")
end
local function sound(name, x, y, z, volume)
    if SFX[name] then audio_sample_play(SFX[name], { x = x, y = y, z = z }, volume or 1) end
end
local function say(m, name, volume) sound(name, m.pos.x, m.pos.y + 200, m.pos.z, volume) end
-- The ki aura is heard only while he powers up, as in Tenkaichi 3: one long sound, cut when he lets go. Each player has their own.
local HUM, humming = {}, {}
local function hum(m)
    local i = m.playerIndex
    HUM[i] = HUM[i] or audio_sample_load("broly_aura.mp3")
    SFX.aura, humming[i] = HUM[i], true
    say(m, "aura")
end
local function quiet(i)
    if humming[i] then audio_sample_stop(HUM[i]) end
    humming[i] = nil
end

------------------------------------------------------------------------------------------------------------------------
-- Voice: Tenkaichi's Legendary Broly, by the line numbers the games use
------------------------------------------------------------------------------------------------------------------------

-- LINES
local LINE = {
    point = { 6 }, crossed = { 4 },
    blow = { 59, 62, 78, 80, 89, 92, 93 }, finish = { 87, 90 }, lariat = { 57, 87 },
    fire = { 90, 92, 91, 58 }, strain = { 47, 48, 54, 52 }, release = { 87, 62, 92 }, gloat = { 3, 8, 65, 85, 75 },
    fly = { 44, 93, 65 }, arrive = { 82, 81, 58 }, laugh = { 65, 108 }, taunt = { 81, 77, 74, 63 },
}
local STOCK = {
    [CHAR_SOUND_ATTACKED] = { 60, 43, 66 }, [CHAR_SOUND_OOOF] = { 69, 70, 64 }, [CHAR_SOUND_OOOF2] = { 45, 43 }, [CHAR_SOUND_DOH] = { 64, 68 }, [CHAR_SOUND_UH] = { 70, 71 },
    [CHAR_SOUND_UH2] = { 71 }, [CHAR_SOUND_UH2_2] = { 69 }, [CHAR_SOUND_EEUH] = { 68 }, [CHAR_SOUND_WHOA] = { 61 }, [CHAR_SOUND_HRMM] = { 72 }, [CHAR_SOUND_WAH2] = { 78 },
    [CHAR_SOUND_YAH_WAH_HOO] = { 67, 78, 80, 59 }, [CHAR_SOUND_HOOHOO] = { 80 }, [CHAR_SOUND_YAHOO] = { 92, 93 }, [CHAR_SOUND_YAHOO_WAHA_YIPPEE] = { 92, 93, 59 },
    [CHAR_SOUND_GROUND_POUND_WAH] = { 87, 90 }, [CHAR_SOUND_TWIRL_BOUNCE] = { 93 }, [CHAR_SOUND_PUNCH_HOO] = { 62, 59 }, [CHAR_SOUND_WAAAOOOW] = { 53 }, [CHAR_SOUND_ON_FIRE] = { 53, 45 },
    [CHAR_SOUND_DYING] = { 42 }, [CHAR_SOUND_DROWNING] = { 51 }, [CHAR_SOUND_HAHA] = { 65, 44 }, [CHAR_SOUND_HAHA_2] = { 65 }, [CHAR_SOUND_HERE_WE_GO] = { 63, 4, 58 }, [CHAR_SOUND_LETS_A_GO] = { 0, 1 },
    [CHAR_SOUND_SO_LONGA_BOWSER] = { 91, 12 }, [CHAR_SOUND_GAME_OVER] = { 42 }, [CHAR_SOUND_IMA_TIRED] = { 41 }, [CHAR_SOUND_MAMA_MIA] = { 74, 77 }, [CHAR_SOUND_OKEY_DOKEY] = { 76 }, [CHAR_SOUND_HELLO] = { 0 },
}
-- END LINES
local lang = mod_storage_load_bool("japanese") and "ja" or "en"
local TAKES = { en = {}, ja = {} }
local function take(n)
    if TAKES[lang][n] == nil then TAKES[lang][n] = audio_sample_load("broly_" .. lang .. "_" .. n .. ".mp3") or false end
    return TAKES[lang][n] or nil
end
local function stock_voice()
    local t = {}
    for sound, list in pairs(STOCK) do
        t[sound] = {}
        for i, n in ipairs(list) do t[sound][i] = take(n) end
    end
    return t
end
-- He says one thing at a time, and Character Select's own voice setting is obeyed.
local mouth, said = {}, nil
local function hush(m)
    if mouth[m.playerIndex] then audio_sample_stop(mouth[m.playerIndex]) end
    mouth[m.playerIndex] = nil
    for _, n in ipairs(STOCK[CHAR_SOUND_YAH_WAH_HOO]) do if TAKES[lang][n] then audio_sample_stop(TAKES[lang][n]) end end
end
local function speak(m, what, chance)
    if chance and math.random() > chance then return end
    local on = _G.charSelect.get_options_status(_G.charSelect.optionTableRef.localVoices)
    if on == 0 or (on == 2 and m.playerIndex ~= 0) then return end
    local n = math.random(#LINE[what])
    if LINE[what][n] == said then n = n % #LINE[what] + 1 end      -- never the same line twice running
    local pick = LINE[what][n]
    said = pick
    hush(m)
    mouth[m.playerIndex] = take(pick)
    if mouth[m.playerIndex] then audio_sample_play(mouth[m.playerIndex], { x = m.pos.x, y = m.pos.y + 300, z = m.pos.z }, 1.3) end
end

------------------------------------------------------------------------------------------------------------------------
-- Effects: fx.lua draws them, this decides when
------------------------------------------------------------------------------------------------------------------------

local Fx, World = BrolyFx, BrolyWorld
local function near(x, y, z, reach)
    local p = gMarioStates[0].pos
    return (p.x - x) ^ 2 + (p.y - y) ^ 2 + (p.z - z) ^ 2 < reach * reach
end
local function shake(x, y, z, hard)
    if near(x, y, z, hard and 4000 or 2200) then set_camera_shake_from_hit(hard and SHAKE_LARGE_DAMAGE or SHAKE_GROUND_POUND) end
end

local function dust(x, y, z, n, r, size)
    local l = gLakituState.pos
    for i = 1, n do
        local a = i / n * 6.28 + math.random() * 0.5
        local px, pz = x + math.cos(a) * r, z + math.sin(a) * r
        -- A puff rolling right past the lens would cover the whole picture.
        if (l.x - px) ^ 2 + (l.z - pz) ^ 2 > 620 * 620 then Fx.dust(px, y + size * 22, pz, size * 78, i % 2 * 2) end
    end
end

-- The ground breaks open: slabs thrown up, dust rolling out.
local function ground_break(x, y, z, size)
    Fx.stones(x, y, z, 14, 22 + size * 9, size * 120, 24 + size * 9)
    dust(x, y, z, 6, size * 120, size * 0.8)
end

local function light_up(x, y, z, k) if near(x, y, z, 5000) then flash = math.max(flash, k) end end
-- A star of light, needles and a hard green dome, then fire that cools to plum smoke and breaks up.
local function explosion(x, y, z, size, after)
    -- Flat drawings would be sliced by the ground, so they stand on it and lean toward the viewer.
    local floor = find_floor_height(x, y + 200, z)
    if floor > -10000 then y = math.max(y, floor + size * 0.75) end
    Fx.explosion(x, y, z, size)
    Fx.stones(x, y - size * 0.5, z, 14, 34, size * 0.7, 36)
    if not after then light_up(x, y, z, 170) end        -- one flash to a blast, however long it goes on
    sound("explode", x, y, z, after and 0.6)
    shake(x, y, z, true)
end

-- A blow is heard and felt, with nothing drawn. (Movie 8 shows only speed lines on most of his blows.)
local function impact(x, y, z, heavy) sound(heavy and "hit_heavy" or "hit" .. math.random(2), x, y, z) end

-- Instant Transmission: he thins into upright lines that shoot straight up.
local function vanish(m, back)
    Fx.transmit(m.pos.x, m.pos.y, m.pos.z, back)
    say(m, "teleport")
end

------------------------------------------------------------------------------------------------------------------------
-- His ki. Powering up fills it, and it slowly runs out until he powers up again. There is no meter on screen: the aura is the
-- meter, tall and bright when he is full, sinking in and thinning as it goes, and gone when it is empty.
-- Standing, it is laid over him like the cel over his drawing; moving, it is at his back and shows all round him.
------------------------------------------------------------------------------------------------------------------------

local function ki(m, s) return ((m.flags & MARIO_WING_CAP) ~= 0 or m.action == ACT_BROLY_POWER) and 1 or s.charge end
local function aura_wanted(m, s)
    if s.hidden or s.thin or s.dome or not is_broly(m) or not gNetworkPlayers[m.playerIndex].connected then return 0 end
    if m.playerIndex == 0 and m.area and m.area.camera and (m.area.camera.mode == CAMERA_MODE_C_UP or m.area.camera.mode == CAMERA_MODE_INSIDE_CANNON) then return 0 end
    return math.min(1, ki(m, s) * 2.2) ^ 0.8 * ((m.flags & MARIO_VANISH_CAP) ~= 0 and 0.5 or 1)
end
local function still(m) return m.action == ACT_IDLE or m.action == ACT_PANTING or m.action == ACT_BROLY_POWER or m.action == ACT_BROLY_CANNON or m.action == ACT_BROLY_GIANT end
local function keep_aura(m, s)
    if (s.aura and not s.aura.gone) or aura_wanted(m, s) == 0 then return end
    s.aura = Fx.aura(m, function(o, e)
        local want, full = aura_wanted(m, s), ki(m, s)
        if want == 0 then
            e.power = math.max(0, e.power - 0.25)      -- below nothing it would wrap round to solid
            if e.power <= 0 then e.stop = true end
        else
            e.power, e.rise = e.power + math.max(-0.1, math.min(0.25, want - e.power)), math.min(1, e.rise + 0.12)
            e.full = e.full + (full - e.full) * 0.12
        end
        local before = still(m)
        if e.blades == before then e.rise = before and 0.25 or 1 end
        e.blades = not before
        e.floor = (m.action & (ACT_FLAG_AIR | ACT_FLAG_SWIMMING)) == 0
        local g, l = m.marioObj.header.gfx, gLakituState.pos
        local x, y, z = g.pos.x, g.pos.y, g.pos.z
        local dx, dy, dz = l.x - x, l.y - y - CHEST, l.z - z
        local flat = math.max(1, math.sqrt(dx * dx + dz * dz))
        local far = math.max(1, math.sqrt(flat * flat + dy * dy))
        e.dx, e.dz = dx / flat, dz / flat
        -- It streams back the way he came: how fast he crosses the picture turns it over.
        local mx, my, mz = x - (e.px or x), y - (e.py or y), z - (e.pz or z)
        e.px, e.py, e.pz = x, y, z
        if mx * mx + my * my + mz * mz > 300 * 300 then mx, my, mz = 0, 0, 0 end
        local across = mx * e.dz - mz * e.dx
        local ax, ay = -across / 46, math.max(-0.7, 1 - my / 60)
        local n = math.max(0.1, math.sqrt(ax * ax + ay * ay))
        e.ax, e.ay = (e.ax or 0) + (ax / n - (e.ax or 0)) * 0.35, (e.ay or 1) + (ay / n - (e.ay or 1)) * 0.35
        n = math.max(0.1, math.sqrt(e.ax ^ 2 + e.ay ^ 2))
        e.fx, e.fy = e.ax / n, e.ay / n
        e.drag = e.drag + (math.min(1, math.sqrt(across * across + my * my) / 70) - e.drag) * 0.35
        -- Nearer the viewer it would loom and farther it would shrink, so it is drawn that much smaller or larger.
        local out = before and math.min(190, far * 0.35) or -120
        -- Where there is hardly room for him the blades draw in close, or the ceiling would slice them.
        local tight = find_ceil_height(x, y + 200, z) - y < 640
        if not before then                             -- a wall just behind him would cut it off
            for side = -1, 1 do
                local sx, sz = e.dz * side * 170, -e.dx * side * 170
                local hit = BrolyRay(x + sx, y + CHEST, z + sz, -e.dx * 160, 0, -e.dz * 160)
                if hit and hit.surface then
                    tight = true
                    out = math.max(out, 25 - math.sqrt((hit.hitPos.x - x - sx) ^ 2 + (hit.hitPos.z - z - sz) ^ 2))
                end
            end
            e.out = (e.out or out) + (out - (e.out or out)) * 0.4
            out = e.out
        end
        e.reach = e.reach + ((tight and 0.2 or 0.25 + 0.85 * full) - e.reach) * 0.3
        o.oPosX, o.oPosY, o.oPosZ = x + dx / far * out, y + dy / far * out, z + dz / far * out
        e.scale = 1 - out / far
        o.oPosY = o.oPosY + CHEST * out / far
        -- How much of him one pixel covers (at 1080 lines), for how finely his ki is drawn.
        local slope = math.tan(math.rad((_G.brolyFov or get_current_fov()) / 2))
        e.shift, e.grain, e.anchor = out, far * slope / 540, { x = x, y = y, z = z, dx = dx, dy = dy, dz = dz, far = far, chest = CHEST, wide = slope * 2.04 }
    end)
end

------------------------------------------------------------------------------------------------------------------------
-- Hitting things
------------------------------------------------------------------------------------------------------------------------

World.sound, World.shake, World.explosion = sound, shake, explosion
local strike = World.strike
local LISTS = { OBJ_LIST_GENACTOR, OBJ_LIST_PUSHABLE, OBJ_LIST_DESTRUCTIVE, OBJ_LIST_SURFACE }

-- Something he could pick up right in front of him: then B is Mario's own grab.
local HANDLED = { [id_bhvBobomb] = 1, [id_bhvChuckya] = 1, [id_bhvKingBobomb] = 1, [id_bhvBowser] = 1 }      -- he has his own way with these
local function can_grab(m)
    for _, list in ipairs(LISTS) do
        local o = obj_get_first(list)
        while o ~= nil do
            if (o.oInteractType & INTERACT_GRABBABLE) ~= 0 and (o.oInteractionSubtype & INT_SUBTYPE_NOT_GRABBABLE) == 0 and o.oHeldState == HELD_FREE and not HANDLED[World.kind_of(o)] then
                local dx, dz = o.oPosX - m.pos.x, o.oPosZ - m.pos.z
                local r = 150 + o.hitboxRadius
                if dx * dx + dz * dz < r * r and math.abs(o.oPosY - m.pos.y) < 260 and math.abs(s16(atan2s(dz, dx) - m.faceAngle.y)) < 0x3000 then return o end
            end
            o = obj_get_next(o)
        end
    end
end

-- Bowser's tail within his reach, which is three times Mario's. He may be taken only when the game itself would allow it.
local TIRED = { [4] = 1, [5] = 1, [6] = 1, [19] = 1, [20] = 1 }       -- dying, waiting to start, taking his bow, leaping back on, about to talk
local function bowser_by_tail(m)
    if m.playerIndex ~= 0 or m.heldObj or m.invincTimer > 0 then return end
    local t = obj_get_nearest_object_with_behavior_id(m.marioObj, id_bhvBowserTailAnchor)
    local b = t and t.parentObj
    if not b or t.oAction == 1 or b.oHeldState ~= HELD_FREE or TIRED[b.oAction] or b.oOpacity < 100 then return end
    local dx, dz = t.oPosX - m.pos.x, t.oPosZ - m.pos.z
    if dx * dx + dz * dz > 330 * 330 or math.abs(t.oPosY - m.pos.y) > 260 or math.abs(s16(atan2s(dz, dx) - m.faceAngle.y)) > 0x4000 then return end
    t.oAction, b.oIntangibleTimer = 2, 0
    m.interactObj, m.usedObj, m.faceAngle.y, m.forwardVel = b, b, b.oMoveAngleYaw, 0
    return ACT_PICKING_UP_BOWSER
end

------------------------------------------------------------------------------------------------------------------------
-- Ki blast. Tapped it is a ball in one hand. Held it goes up over his head and grows to twice his size while he laughs.
-- Thrown, it swells as it goes (63:46), ploughs through whatever it meets, and goes off where it comes to ground (49:50).
------------------------------------------------------------------------------------------------------------------------

local function shot_init(o)
    o.oFlags = OBJ_FLAG_UPDATE_GFX_POS_AND_ANGLE
    network_init_object(o, true, { "oAction", "oVelX", "oVelY", "oVelZ", "oBehParams2ndByte", "oAnimState" })
end
local shots, blooms, rolling = {}, {}, {}
local GIANT = 430                -- how much bigger than the ball in his palm it gets
local function might(load) return load >= 0.9 and World.ALL or 6 + 8 * load end
hook_event(HOOK_UPDATE, function()
    for i = #rolling, 1, -1 do                         -- it goes on going off, even while the game holds still to show a star
        local b = rolling[i]
        b.t = b.t + 1
        if b.t % 7 == 5 then
            local a = b.t * 1.9
            local x, z = b.x + math.cos(a) * 760 * b.load, b.z + math.sin(a) * 760 * b.load
            local floor = find_floor_height(x, b.y + 300, z)
            if floor > -10000 and math.abs(floor - b.y) < 1700 then
                explosion(x, floor + 200, z, 420 + 160 * b.load, true)
            end
        end
        if b.t > 20 then table.remove(rolling, i) end
    end
    for i = #blooms, 1, -1 do
        local e = blooms[i]
        e.bloom = e.bloom + 1
        e.r = e.r * (e.bloom < 5 and 1.13 or 0.8)
        if e.bloom > 9 or e.gone then
            e.stop = true
            table.remove(blooms, i)
        end
    end
end)
local function clear_shots()
    shots, blooms, rolling = {}, {}, {}
    lines, shock, flash, shock_at = 0, 0, 0, nil
    for _, s in pairs(S) do
        s.pass, s.contact, s.awe, s.orb, s.lift, s.dome = nil, nil, nil, nil, nil, nil
    end
end
hook_event(HOOK_ON_WARP, clear_shots)
hook_event(HOOK_ON_LEVEL_INIT, clear_shots)
hook_event(HOOK_ON_OBJECT_UNLOAD, function(o)
    local shot = shots[o._pointer]
    if shot and shot.orb then shot.orb.stop = true end
    shots[o._pointer] = nil
end)
local function shot_loop(o)
    local owner = network_local_index_from_global(o.oBehParams2ndByte)
    local m = owner and gMarioStates[owner]
    if not m or not gNetworkPlayers[owner].connected then obj_mark_for_deletion(o) return end
    local shot, load = shots[o._pointer], o.oAnimState / 100
    if not shot then
        local s = S[m.playerIndex]
        local orb = s.pass
        shot = { orb = orb, met = orb and orb.met or {} }
        shots[o._pointer], s.pass = shot, nil
    end
    local e = shot.orb
    if o.oAction == 0 then
        local r = math.min(150 + 560 * load, 58 + GIANT * load + o.oTimer * (6 + 8 * load))
        local great = load >= 0.5
        if not e or e.gone then                        -- the very ball that was in his hand
            e = Fx.ball(o.oPosX, o.oPosY, o.oPosZ, r)
            shot.orb = e
        end
        e.charge = nil
        local hit = BrolyRay(o.oPosX, o.oPosY, o.oPosZ, o.oVelX, o.oVelY, o.oVelZ)
        if hit and hit.surface then                    -- it goes off against what it hits, and leaves its mark there
            local n = hit.surface.normal
            o.oPosX, o.oPosY, o.oPosZ = hit.hitPos.x, hit.hitPos.y, hit.hitPos.z
            if not hit.surface.object then
                local mark = Fx.crater(o.oPosX, o.oPosY, o.oPosZ, n.x, n.y, n.z, 260 + 420 * load)
                shot.floorMarked = n.y > .6 and mark and not mark.gone
            end
        else
            o.oPosX, o.oPosY, o.oPosZ = o.oPosX + o.oVelX, o.oPosY + o.oVelY, o.oPosZ + o.oVelZ
        end
        e.x, e.y, e.z, e.r = o.oPosX, o.oPosY, o.oPosZ, r
        local met = strike(m, o.oPosX, o.oPosY, o.oPosZ, r, shot.met, true, might(load))
        if (met and (not great or World.big(met))) or (hit and hit.surface) or o.oTimer > 45 then
            o.oAction = 1
            network_send_object(o, true)
        end
    elseif o.oAction == 1 then
        o.oAction = 2
        shot.orb = nil
        if load >= 0.9 then
            if e then e.stop = true end
            Fx.detonate(o.oPosX, o.oPosY, o.oPosZ, 520 + 980 * load, shot.floorMarked)
            light_up(o.oPosX, o.oPosY, o.oPosZ, 155)
        elseif e and load >= 0.5 then
            e.bloom = 0
            blooms[#blooms + 1] = e
            light_up(o.oPosX, o.oPosY, o.oPosZ, 235)
        elseif e then
            e.stop = true
        end
        if load < 0.9 then
            explosion(o.oPosX, o.oPosY, o.oPosZ, 430 + 870 * load)
        else
            sound("blast", o.oPosX, o.oPosY, o.oPosZ)
            shake(o.oPosX, o.oPosY, o.oPosZ, true)
            Fx.stones(o.oPosX, o.oPosY, o.oPosZ, 10, 40, 700, 64)
        end
        if load >= 0.5 then rolling[#rolling + 1] = { x = o.oPosX, y = o.oPosY, z = o.oPosZ, load = load, t = 0 } end
        o.oTimer = 0
    end
    -- It reaches out for a few frames: while something broken waits to be cleared away, the game hides all that comes after it in its lists.
    if o.oAction == 2 then
        if o.oTimer < 4 then strike(m, o.oPosX, o.oPosY, o.oPosZ, 520 + 980 * load, shot.met, true, might(load)) end
        if o.oTimer > 12 then obj_mark_for_deletion(o) end
    end
end
local id_shot = hook_behavior(nil, OBJ_LIST_GENACTOR, true, shot_init, shot_loop, "bhvBrolyKiBlast")

-- The ball gathers in his palm: hand positions come from the animation itself.
local function gather(m, s, clip, frame, first, last)
    local h = BROLY_HAND[clip]
    local i = math.min(frame, BROLY_FRAMES[clip] - 1) * 3
    local x, y, z = from_body(m, h[i + 1], h[i + 2], h[i + 3])
    if frame == first then
        if s.orb then s.orb.stop = true end           -- another player's step can come twice: one ball only
        s.orb = Fx.ball(x, y, z, 10)
        say(m, "charge")                              -- no line here: only the ball is heard gathering
    end
    if s.orb and frame >= first and frame < last then
        local k = (frame - first) / (last - first)
        s.orb.x, s.orb.y, s.orb.z, s.orb.r, s.orb.charge = x, y, z, 12 + 46 * k, k
    end
    return x, y, z
end
local function drop_orb(s)
    if s.orb then s.orb.stop = true end
    s.orb = nil
end
local function fire(m, s, x, y, z, down, load)
    load = load or 0
    local contact = load > 0.4 and s.contact
    s.contact = nil
    if contact then x, y, z = contact.x, contact.y, contact.z end
    if load > 0.4 and s.orb then s.orb.met = s.struck end
    if s.pass then s.pass.stop = true end
    s.pass, s.passed, s.orb = s.orb, 8, nil
    Fx.rings(x, y, z, 40, 330 + 700 * load, 12, 2)
    say(m, "fire")
    if load < 0.3 then speak(m, "fire") end          -- after that he is laughing
    if m.playerIndex ~= 0 then return end
    lines = 7 + math.floor(7 * load)
    local speed = 88 - 14 * load
    spawn_sync_object(id_shot, E_MODEL_NONE, x, y, z, function(o)
        o.oBehParams2ndByte, o.oAnimState = network_global_index_from_local(0), math.floor(load * 100)
        if contact then o.oAction = 1 return end
        o.oVelX, o.oVelY, o.oVelZ = sins(m.faceAngle.y) * speed, down and -46 or -5 - 20 * load, coss(m.faceAngle.y) * speed
        local at, dx, dy, dz = World.target(m, x, y, z, 3600 + 1400 * load)
        if at then o.oVelX, o.oVelY, o.oVelZ = dx * speed, dy * speed, dz * speed end
    end)
end

------------------------------------------------------------------------------------------------------------------------
-- Actions
------------------------------------------------------------------------------------------------------------------------

local function play(m, name)
    local a = m.marioObj.header.gfx.animInfo
    if m.actionTimer == 0 or m.actionState == 0xF0 then
        a.animID = -1
        a.animFrame, a.animFrameAccelAssist, a.animAccel, a.animYTrans = -1, 0, 0, 0
        m.actionState = 0
    end
    smlua_anim_util_set_animation(m.marioObj, "broly_" .. name)
end
local function turn(m, rate)
    if (m.input & INPUT_NONZERO_ANALOG) ~= 0 then
        m.faceAngle.y = m.intendedYaw - approach_s32(s16(m.intendedYaw - m.faceAngle.y), 0, rate, rate)
    end
end
local pressed = function(m, b) return (m.controller.buttonPressed & b) ~= 0 end
local held = function(m, b) return (m.controller.buttonDown & b) ~= 0 end
local function walk_off(m)
    local step = perform_ground_step(m)
    if step == GROUND_STEP_LEFT_GROUND then return set_mario_action(m, ACT_FREEFALL, 0) end
end

-- The engine starts a conversation with anyone near who is standing or moving. One of the object group is busy with his hands.
local ATTACK = ACT_GROUP_OBJECT | ACT_FLAG_MOVING | ACT_FLAG_ATTACKING | ACT_FLAG_ALLOW_VERTICAL_WIND_ACTION
ACT_BROLY_RUSH = allocate_mario_action(ATTACK)
ACT_BROLY_LARIAT = allocate_mario_action(ATTACK)
ACT_BROLY_CANNON = allocate_mario_action(ACT_GROUP_STATIONARY | ACT_FLAG_STATIONARY | ACT_FLAG_ATTACKING)
ACT_BROLY_AIR_CANNON = allocate_mario_action(ACT_GROUP_AIRBORNE | ACT_FLAG_AIR | ACT_FLAG_ATTACKING)
ACT_BROLY_POWER = allocate_mario_action(ACT_GROUP_STATIONARY | ACT_FLAG_STATIONARY | ACT_FLAG_ATTACKING)
ACT_BROLY_FLIGHT = allocate_mario_action(ACT_GROUP_AIRBORNE | ACT_FLAG_AIR | ACT_FLAG_ALLOW_VERTICAL_WIND_ACTION)
ACT_BROLY_DOOR = allocate_mario_action(ACT_GROUP_CUTSCENE | ACT_FLAG_STATIONARY | ACT_FLAG_INTANGIBLE)
ACT_BROLY_ARRIVE = allocate_mario_action(ACT_GROUP_CUTSCENE | ACT_FLAG_STATIONARY | ACT_FLAG_INTANGIBLE)
ACT_BROLY_CHARGE = allocate_mario_action(ACT_GROUP_CUTSCENE | ACT_FLAG_MOVING | ACT_FLAG_INTANGIBLE)
ACT_BROLY_VAULT = allocate_mario_action(ACT_GROUP_CUTSCENE | ACT_FLAG_MOVING)
ACT_BROLY_GIANT = allocate_mario_action(ACT_GROUP_STATIONARY | ACT_FLAG_STATIONARY | ACT_FLAG_ATTACKING)
ACT_BROLY_SEIZE = allocate_mario_action(ACT_GROUP_STATIONARY | ACT_FLAG_STATIONARY | ACT_FLAG_ATTACKING)
ACT_BROLY_SMASH = allocate_mario_action(ACT_GROUP_STATIONARY | ACT_FLAG_STATIONARY | ACT_FLAG_ATTACKING)
ACT_BROLY_TAUNT = allocate_mario_action(ACT_GROUP_STATIONARY | ACT_FLAG_STATIONARY)
ACT_BROLY_BULL = allocate_mario_action(ATTACK)
ACT_BROLY_RUN_CANNON = allocate_mario_action(ACT_GROUP_MOVING | ACT_FLAG_MOVING)
ACT_BROLY_HURL = allocate_mario_action(ACT_GROUP_MOVING | ACT_FLAG_MOVING)

-- A pose never confers armor or holds the player in place. Let the normal idle
-- handler process the very same jump, punch or stick input that ended it.
hook_mario_action(ACT_BROLY_TAUNT, { every_frame = function(m)
    local pose = m.actionArg == 0 and "point" or "crossed"
    local t = m.actionTimer
    if not is_broly(m) or (m.input & (INPUT_NONZERO_ANALOG | INPUT_A_PRESSED | INPUT_B_PRESSED | INPUT_Z_DOWN | INPUT_OFF_FLOOR)) ~= 0
            or pressed(m, X_BUTTON | Y_BUTTON) or t >= BROLY_FRAMES[pose] then
        if t < BROLY_FRAMES[pose] then hush(m) end
        return set_mario_action(m, ACT_IDLE, 0)
    end
    play(m, pose)
    if t == (pose == "point" and 24 or 35) then speak(m, pose) end
    mario_set_forward_vel(m, 0)
    stationary_ground_step(m)
    m.actionTimer = t + 1
    return 0
end })

-- Rush Combo: four chained blows and the spinning kick. The clip's own steps carry him. A blow lands on the frames its fist
-- or foot is all the way out, and makes one sound, as in Tenkaichi 3: the hit, or the swing if it finds nothing.
local RUSH = {
    { from = 6, to = 7, x = -40, y = 270, z = 210 },
    { from = 4, to = 6, x = 40, y = 270, z = 210 },
    { from = 4, to = 6, x = -40, y = 280, z = 200 },
    { from = 5, to = 6, x = 40, y = 260, z = 210 },
    { from = 3, to = 5, x = 0, y = 230, z = 230, heavy = true, leave = 14 },
}
-- A blow's step takes him up to whoever it is for and no nearer, and never over an edge.
local ARM, STEPS = 125, {}
for i = 1, 5 do
    STEPS[i] = 0
    for _, v in ipairs(BROLY_TRAVEL["rush" .. i]) do STEPS[i] = STEPS[i] + v end
end
local function step_in(m, v, foe)
    if foe and foe.activeFlags ~= ACTIVE_FLAG_DEACTIVATED and v > 0 then
        local f = World.gap(m, foe)
        if f then v = math.max(0, math.min(v, f - ARM)) end
    end
    if v > 0 and find_floor_height(m.pos.x + sins(m.faceAngle.y) * (v + 60), m.pos.y + 120, m.pos.z + coss(m.faceAngle.y) * (v + 60)) < m.pos.y - 160 then v = 0 end
    mario_set_forward_vel(m, v)
end
local BREATH = 9                 -- the last blow waits this long, so it lands .46 s after the one before
hook_mario_action(ACT_BROLY_RUSH, { every_frame = function(m)
    local s, step = S[m.playerIndex], math.max(1, math.min(5, m.actionArg))
    local t, r, frames = m.actionTimer, RUSH[step], BROLY_FRAMES["rush" .. step]
    local ending = t >= frames
    if t == 0 then
        s.struck, s.queued, s.landed = {}, false, false
        local foe, gap, yaw = World.foe(m, 520)
        if foe then m.faceAngle.y = yaw else turn(m, 0x3000) end
        s.foe, s.stride = foe, foe and math.max(0, math.min(1.6, (gap - ARM) / STEPS[step])) or 1.1      -- he steps in as far as he needs to, not through them
        if step == 1 or step == 5 then speak(m, step == 5 and "finish" or "blow") end      -- one shout to begin and one to finish
    end
    if t == frames then m.actionState = 0xF0 end
    play(m, ending and step < 5 and "rush" .. step .. "_end" or "rush" .. step)
    if pressed(m, B_BUTTON) and t > 0 then s.queued = true end
    step_in(m, (BROLY_TRAVEL["rush" .. step][t + 1] or 0) * s.stride, s.foe)
    local off = walk_off(m)
    if off then return off end
    if t >= r.from and t <= r.to then
        local x, y, z = from_body(m, r.x, r.y, r.z)
        local o = strike(m, x, y - 110, z, 190, s.struck, false, r.heavy and 3 or 1)
        if r.heavy and not o then                      -- the kick takes a door off
            o = World.door_ahead(m, x, y, z, 210)
            if o then World.break_door(m, o, m.pos.x, y, m.pos.z) end
        end
        if o then
            if not s.landed then impact(x, y, z, r.heavy) end
            shake(x, y, z)
            s.landed = true
        elseif t == r.to and not s.landed then
            say(m, r.heavy and "swing_heavy" or "swing" .. math.random(2))
        end
    end
    m.actionTimer = t + 1
    if step < 5 and s.queued and t >= frames - 2 + (step == 4 and BREATH or 0) and t > r.from then return set_mario_action(m, ACT_BROLY_RUSH, step + 1) end
    if t > r.to + 1 and (m.input & INPUT_A_PRESSED) ~= 0 then return set_jump_from_landing(m) end
    if (ending or t > (r.leave or 99)) and not (step == 4 and s.queued) and (m.input & INPUT_NONZERO_ANALOG) ~= 0 then return set_mario_action(m, ACT_WALKING, 0) end
    if (step < 5 and t >= frames + BROLY_FRAMES["rush" .. step .. "_end"] - 1) or (step == 5 and t >= frames - 1) then return set_mario_action(m, ACT_IDLE, 0) end
    return 0
end }, INT_PUNCH)

-- He goes on through where the door was.
local function go_through(m, s, door)
    m.usedObj, m.interactObj = door, door
    s.x, s.z = m.pos.x, m.pos.z
    return set_mario_action(m, ACT_BROLY_CHARGE, (math.abs(s16(door.oMoveAngleYaw - atan2s(door.oPosZ - m.pos.z, door.oPosX - m.pos.x))) <= 0x4000 and 1 or 2) | (door.oInteractType == INTERACT_WARP_DOOR and 4 or 0))
end
local function into_wall(m, x, y, z)
    ground_break(x, m.pos.y, z, 1.4)
    local w = m.wall and not m.wall.object and m.wall.normal
    if w then
        local hit = BrolyRay(m.pos.x + w.x * 40, m.pos.y + 230, m.pos.z + w.z * 40, -w.x * 300, 0, -w.z * 300)
        if hit and hit.surface then Fx.crater(hit.hitPos.x, hit.hitPos.y, hit.hitPos.z, hit.surface.normal.x, hit.surface.normal.y, hit.surface.normal.z, 210) end
    end
    say(m, "slam")
    shake(x, y, z, true)
end

hook_mario_action(ACT_BROLY_LARIAT, { every_frame = function(m)
    local s, t = S[m.playerIndex], m.actionTimer
    if t == 0 then
        s.struck, s.carry, s.stopped = {}, math.max(m.forwardVel, 26), false
        if m.playerIndex == 0 then lines = 16 end
    end
    play(m, "lariat")
    if t == 1 and m.actionArg == 0 then speak(m, "lariat") end
    if t == 2 then say(m, "swing_heavy") end
    if t == 3 and m.actionArg == 0 and held(m, B_BUTTON) then return set_mario_action(m, ACT_BROLY_BULL, 0) end      -- still held, he does not stop at one
    turn(m, t < 5 and 0xA00 or 0x200)
    s.carry = s.carry * (t < 7 and 0.99 or 0.8)
    mario_set_forward_vel(m, s.stopped and 0 or (BROLY_TRAVEL.lariat[t + 1] or 0) * 1.2 + s.carry * 1.7)
    local step = perform_ground_step(m)
    if step == GROUND_STEP_LEFT_GROUND then return set_mario_action(m, ACT_FREEFALL, 0) end
    if t >= 2 and t <= 10 then
        local x, y, z = from_body(m, 0, 220, 190)
        local o = strike(m, x, y - 60, z, 240, s.struck, false, 3)
        if World.big(o) then s.stopped = true end      -- a boss takes the whole weight of it, and stops him
        -- A door does not even slow him down: it goes, and he goes on through.
        local door = World.door_ahead(m, x, y, z, 230)
        if door and World.break_door(m, door, m.pos.x, y, m.pos.z) then
            impact(x, y, z, true)
            return go_through(m, s, door)
        end
        if o then
            impact(x, y, z, true)
            shake(x, y, z)
        end
        if t % 2 == 0 then dust(m.pos.x, m.pos.y, m.pos.z, 2, 120, 1) end
        if step == GROUND_STEP_HIT_WALL and not s.struck.wall then
            s.struck.wall = true
            into_wall(m, x, y, z)
        end
    end
    m.actionTimer = t + 1
    if t > 11 and (m.input & INPUT_A_PRESSED) ~= 0 then return set_jump_from_landing(m) end
    if t > 13 and (m.input & INPUT_NONZERO_ANALOG) ~= 0 then return set_mario_action(m, ACT_WALKING, 0) end
    if t >= BROLY_FRAMES.lariat - 1 then return set_mario_action(m, ACT_IDLE, 0) end
    return 0
end }, INT_PUNCH)

-- The charge: both arms out, at a dead run, through Gohan and Trunks and whoever else is there (52:54). It lasts as long as B
-- is held, steers, and ends in the lariat's own swing.
local LONGEST = 150
hook_mario_action(ACT_BROLY_BULL, { every_frame = function(m)
    local s, t = S[m.playerIndex], m.actionTimer
    if t % 4 == 0 then s.struck = {} end                 -- whoever is still in his way is hit again
    if t == 0 then say(m, "leap") end
    play(m, "charge")
    turn(m, 0x420)
    mario_set_forward_vel(m, approach_f32(math.max(m.forwardVel, 60), 98, 6, 6))
    local step = perform_ground_step(m)
    if step == GROUND_STEP_LEFT_GROUND and m.pos.y - find_floor_height(m.pos.x, m.pos.y, m.pos.z) < 330 then      -- a step down is nothing to legs that long
        m.pos.y, step = find_floor_height(m.pos.x, m.pos.y, m.pos.z), GROUND_STEP_NONE
    end
    if step == GROUND_STEP_LEFT_GROUND then
        mario_set_forward_vel(m, 48)
        return set_mario_action(m, ACT_FREEFALL, 0)
    end
    if m.playerIndex == 0 then lines = math.max(lines, 4) end
    local x, y, z = from_body(m, 0, 220, 150)
    local o = strike(m, x, y - 60, z, 290, s.struck, false, 3)
    o = strike(m, m.pos.x, y - 60, m.pos.z, 250, s.struck, false, 3) or o      -- and whoever he has only just gone past
    local door = World.door_ahead(m, x, y, z, 260)
    if door and World.break_door(m, door, m.pos.x, y, m.pos.z) then
        impact(x, y, z, true)
        return go_through(m, s, door)
    end
    if o then
        impact(x, y, z, true)
        shake(x, y, z)
    end
    if step == GROUND_STEP_HIT_WALL then
        into_wall(m, x, y, z)
        mario_set_forward_vel(m, 0)
        return set_mario_action(m, ACT_BROLY_LARIAT, 2)
    end
    m.actionTimer = t + 1
    if (m.input & INPUT_A_PRESSED) ~= 0 then
        mario_set_forward_vel(m, 48)
        return set_jump_from_landing(m)
    end
    if World.big(o) or (t > 4 and not held(m, B_BUTTON)) or t > LONGEST then
        mario_set_forward_vel(m, 40)
        return set_mario_action(m, ACT_BROLY_LARIAT, 1)
    end
    return 0
end }, INT_PUNCH)

-- A blast on the run (63:44): the light gathers in his open hand and is thrown, and his legs never stop. Held, it goes on
-- growing in his hand; if he stops to do it properly it becomes the giant ball.
hook_mario_action(ACT_BROLY_RUN_CANNON, { every_frame = function(m)
    local s, t = S[m.playerIndex], m.actionTimer
    local throwing = m.actionArg == 1
    local clip = throwing and "run_throw" or "run_ball"
    if (m.input & INPUT_NONZERO_ANALOG) == 0 and not throwing and t >= 5 and held(m, Y_BUTTON) then return set_mario_action(m, ACT_BROLY_GIANT, 0) end
    local phase = t == 0 and not throwing and m.marioObj.header.gfx.animInfo.animFrame
    play(m, clip)
    if phase then m.marioObj.header.gfx.animInfo.animFrame = phase % BROLY_FRAMES.run end      -- the same step he was on
    update_walking_speed(m)
    local off = perform_ground_step(m) == GROUND_STEP_LEFT_GROUND
    local h, i = BROLY_HAND[clip], math.max(0, m.marioObj.header.gfx.animInfo.animFrame) % BROLY_FRAMES[clip] * 3
    if throwing then i = math.min(t, BROLY_FRAMES[clip] - 1) * 3 end
    local x, y, z = from_body(m, h[i + 1], h[i + 2], h[i + 3])
    if not throwing then
        if t == 0 then
            if s.orb then s.orb.stop = true end
            s.orb, s.load = Fx.ball(x, y, z, 10), 0
            say(m, "charge")
        end
        s.load = math.max(0, math.min(0.38, (t - 6) / 80))
        if s.orb then s.orb.x, s.orb.y, s.orb.z, s.orb.r, s.orb.charge = x, y, z, 12 + 46 * math.min(1, t / 6) + 90 * s.load, 1 end
        m.actionTimer = t + 1
        if off or (t >= 5 and not held(m, Y_BUTTON)) or t > 150 then
            if off then
                fire(m, s, x, y, z, false, s.load)
                return set_mario_action(m, ACT_FREEFALL, 0)
            end
            m.actionArg, m.actionTimer = 1, 0
            say(m, "swing1")
        end
        return 0
    end
    if s.orb and t < 5 then s.orb.x, s.orb.y, s.orb.z = x, y, z end
    if t == 5 or (off and t < 5) then fire(m, s, x, y, z, false, s.load) end
    m.actionTimer = t + 1
    if off then return set_mario_action(m, ACT_FREEFALL, 0) end
    if t > 6 and (m.input & INPUT_A_PRESSED) ~= 0 then return set_jump_from_landing(m) end
    if t >= 11 then return set_mario_action(m, ACT_WALKING, 0) end
    return 0
end })

-- Someone he only carries, sent as far as he can throw them. Z still puts them down.
hook_mario_action(ACT_BROLY_HURL, { every_frame = function(m)
    local t = m.actionTimer
    play(m, "throw")
    turn(m, 0x600)
    if t == 2 then speak(m, "finish") end
    if t == 3 then say(m, "swing_heavy") end
    if t == 5 and World.hurl(m, m.faceAngle.y) then
        shake(m.pos.x, m.pos.y, m.pos.z)
        if m.playerIndex == 0 then lines = 8 end
    end
    m.actionTimer = t + 1
    if m.pos.y > m.floorHeight + 4 then
        mario_set_forward_vel(m, m.forwardVel * 0.95)
        perform_air_step(m, 0)
    else
        mario_set_forward_vel(m, 0)
        stationary_ground_step(m)
    end
    if t > 8 and (m.input & (INPUT_NONZERO_ANALOG | INPUT_A_PRESSED)) ~= 0 or t >= BROLY_FRAMES.throw - 1 then
        return set_mario_action(m, m.pos.y > m.floorHeight + 4 and ACT_FREEFALL or ACT_IDLE, 0)
    end
    return 0
end })

hook_mario_action(ACT_BROLY_CANNON, { every_frame = function(m)
    local s, t, n = S[m.playerIndex], m.actionTimer, BROLY_FRAMES.cannon
    if t == n then m.actionState = 0xF0 end
    play(m, t < n and "cannon" or "cannon_end")
    if t < n - 1 then turn(m, 0x700) end
    mario_set_forward_vel(m, 0)
    stationary_ground_step(m)
    local x, y, z = gather(m, s, "cannon", t, 2, n - 1)
    if t == n - 2 and held(m, Y_BUTTON) then return set_mario_action(m, ACT_BROLY_GIANT, 0) end
    if t == n - 1 then fire(m, s, x, y, z, false, 0) end
    m.actionTimer = t + 1
    if t > n + 4 and (m.input & INPUT_A_PRESSED) ~= 0 then return set_jump_from_landing(m) end
    if t > n + 6 and (m.input & INPUT_NONZERO_ANALOG) ~= 0 then return set_mario_action(m, ACT_WALKING, 0) end
    if t >= n + BROLY_FRAMES.cannon_end - 1 then return set_mario_action(m, ACT_IDLE, 0) end
    return 0
end })

-- Still held, up it goes. It takes two seconds to fill, and he may stand there laughing with it as long as he likes.
local FULL, THROWN = 60, 9
hook_mario_action(ACT_BROLY_GIANT, { every_frame = function(m)
    local s, t = S[m.playerIndex], m.actionTimer
    local throwing = m.actionArg == 1
    if t == 0 and not throwing then s.load, s.waited, s.from_x, s.contact = 0, 0, nil, nil end
    local clip = throwing and "giant_throw" or (s.waited < BROLY_FRAMES.giant_up and "giant_up" or "giant")
    if s.clip ~= clip then s.clip, m.actionState = clip, 0xF0 end
    play(m, clip)
    if not throwing or t < THROWN - 2 then
        local foe, _, yaw                              -- left to himself he keeps facing whoever he means it for
        if m.input & INPUT_NONZERO_ANALOG == 0 then foe, _, yaw = World.foe(m, 3200, 0x7000) end
        if foe then m.faceAngle.y = yaw - approach_s32(s16(yaw - m.faceAngle.y), 0, 0x480, 0x480) else turn(m, 0x500) end
    end
    mario_set_forward_vel(m, 0)
    stationary_ground_step(m)
    local h = BROLY_HAND[clip]
    local i = math.max(0, math.min(m.marioObj.header.gfx.animInfo.animFrame, BROLY_FRAMES[clip] - 1)) * 3
    if throwing then i = math.min(t, BROLY_FRAMES[clip] - 1) * 3 end
    local hx, hy, hz = from_body(m, h[i + 1], h[i + 2], h[i + 3])
    if not throwing then
        s.waited, s.load = s.waited + 1, math.min(1, s.load + 1 / FULL)
        local x, y, z = m.pos.x, m.pos.y, m.pos.z
        if s.waited == 6 then s.lift = Fx.lift(x, y, z, 260) end
        if s.waited % 14 == 7 then dust(x, y, z, 3, 170 + 90 * s.load, 1 + 0.4 * s.load) end
        if s.load > 0.5 and s.waited % 9 == 0 then shake(x, y, z, s.load == 1) end
        if s.waited == 14 or (s.waited > 14 and (s.waited - 14) % 50 == 0) then speak(m, "laugh") end
        if s.waited % 30 == 1 and s.waited > 1 and s.load < 1 then say(m, "charge") end
        if m.playerIndex == 0 and s.load == 1 then lines = math.max(lines, 2) end
    end
    -- It stands on his palm. Under a low roof it cannot swell so far.
    local r = 58 + GIANT * s.load ^ 1.4
    local roof = find_ceil_height(hx, hy + 20, hz)
    if not throwing and roof < hy + 2 * r + 40 then r = math.max(90, (roof - hy - 40) * 0.5) end
    if throwing then r = s.orb and s.orb.r or r end
    local k = throwing and math.max(0, 1 - t / THROWN) or 1
    local fx, fz = sins(m.faceAngle.y), coss(m.faceAngle.y)
    local ahead = throwing and (t / THROWN) ^ 2 * r * 0.9 or r * 0.12
    local x, y, z = hx + fx * ahead, hy + r * (0.35 + 0.6 * k) + 10, hz + fz * ahead
    if s.orb and s.waited < 10 and not throwing then       -- up from where it was in his other hand
        s.from_x = s.from_x or { s.orb.x, s.orb.y, s.orb.z }
        local q = s.waited / 10
        x, y, z = s.from_x[1] + (x - s.from_x[1]) * q, s.from_x[2] + (y - s.from_x[2]) * q, s.from_x[3] + (z - s.from_x[3]) * q
    end
    if s.orb then
        s.orb.x, s.orb.y, s.orb.z, s.orb.charge = x, y, z, 1
        s.orb.r = r + (s.load == 1 and not throwing and 7 * math.sin(s.waited * 1.3) or 0)
    end
    m.actionTimer = t + 1
    if not throwing then
        if s.waited > 8 and (not held(m, Y_BUTTON) or s.waited > 450) then
            m.actionArg, m.actionTimer = 1, 0
            say(m, "swing_heavy")
        end
        return 0
    end
    if t >= THROWN - 3 and t <= THROWN and s.load > 0.4 then       -- it comes down on whatever is close to him
        s.struck = t == THROWN - 3 and {} or s.struck or {}
        local a = strike(m, x, math.max(m.pos.y + 200, y - r * 0.5), z, r, s.struck, true, might(s.load))
        local b = strike(m, m.pos.x, m.pos.y + 150, m.pos.z, 330, s.struck, true, might(s.load))
        local boss = World.big(a) and a or World.big(b) and b
        if boss and not s.contact then
            s.contact = { x = boss.oPosX, y = boss.oPosY + 220, z = boss.oPosZ }
        end
    end
    if t == THROWN then
        fire(m, s, x, y, z, false, s.load)
        if s.lift then s.lift.life, s.lift = s.lift.t + 6, nil end
        if s.load > 0.4 then
            s.awe = 80
            ground_break(m.pos.x, m.pos.y, m.pos.z, 1.2 + 1.4 * s.load)
            shake(m.pos.x, m.pos.y, m.pos.z, true)
        end
    end
    if t > THROWN + 6 and (m.input & INPUT_A_PRESSED) ~= 0 then return set_jump_from_landing(m) end
    if t > THROWN + 8 and (m.input & INPUT_NONZERO_ANALOG) ~= 0 then return set_mario_action(m, ACT_WALKING, 0) end
    if t >= BROLY_FRAMES.giant_throw - 1 then return set_mario_action(m, ACT_IDLE, 0) end
    return 0
end })

------------------------------------------------------------------------------------------------------------------------
-- By the head, as he takes Goku (55:46 to 55:57): the open hand, up at arm's length, let go, and the fist
------------------------------------------------------------------------------------------------------------------------

local CLOSE, WAIT, LANDS = 3, 50, 8
-- grips.py has a clip of each of these for everything he can pick up, with his hand and every finger where that one's head is.
local function wrist(m, clip, frame)
    local h = BROLY_HAND[clip]
    local i = frame % BROLY_FRAMES[clip] * 3
    return from_body(m, h[i + 1], h[i + 2], h[i + 3])
end
hook_mario_action(ACT_BROLY_SEIZE, { every_frame = function(m)
    local s, t, o = S[m.playerIndex], m.actionTimer, m.usedObj
    if t == 0 then
        s.grip, s.ready = o and o.activeFlags ~= ACTIVE_FLAG_DEACTIVATED and World.grip(o), false
        if not s.grip then return set_mario_action(m, ACT_IDLE, 0) end
    end
    local hold, seize, grip = BROLY_HOLD[s.grip], "seize_" .. tostring(s.grip), "grip_" .. tostring(s.grip)
    if not hold then return set_mario_action(m, ACT_IDLE, 0) end
    local n = BROLY_FRAMES[seize]
    if t == n then m.actionState = 0xF0 end
    play(m, t < n and seize or grip)
    if t < CLOSE and o then
        -- He goes to exactly where his hand comes down on it, turned so that it is under his hand and not his nose.
        local h = BROLY_HAND[seize]
        local x, z = h[CLOSE * 3 + 1] + hold.x, h[CLOSE * 3 + 3] + hold.z
        local dx, dz = o.oPosX - m.pos.x, o.oPosZ - m.pos.z
        local yaw, v = atan2s(dz, dx), math.max(-60, math.min(110, (math.sqrt(dx * dx + dz * dz) - math.sqrt(x * x + z * z)) / (CLOSE - t)))
        m.faceAngle.y = s16(yaw - atan2s(z, x))
        mario_set_forward_vel(m, v)
        m.vel.x, m.vel.z = sins(yaw) * v, coss(yaw) * v
        if t == 0 then
            if not World.seize(m, o, s.grip) then return set_mario_action(m, ACT_IDLE, 0) end
            say(m, "swing1")
        end
    else
        mario_set_forward_vel(m, 0)
        if t > n then turn(m, 0x500) end
    end
    local off = walk_off(m)
    if off then return off end
    if t >= CLOSE then
        if not World.holds(m) then return set_mario_action(m, ACT_IDLE, 0) end      -- it went off in his hand
        local x, y, z = wrist(m, t < n and seize or grip, t < n and t or t - n)
        World.palm(m, x, y, z, t - CLOSE)
        if t == CLOSE then
            impact(x, y, z)
            shake(x, y, z)
        end
    end
    if t == 15 then speak(m, "taunt", 0.6) end
    if pressed(m, B_BUTTON) and t > CLOSE then s.ready = true end
    m.actionTimer = t + 1
    if t > 14 and (m.input & INPUT_A_PRESSED) ~= 0 then
        World.release(m)
        return set_jump_from_landing(m)
    end
    if (s.ready and t > n) or t > n + WAIT then
        World.let_go(m)
        return set_mario_action(m, ACT_BROLY_SMASH, 0)
    end
    return 0
end })
hook_mario_action(ACT_BROLY_SMASH, { every_frame = function(m)
    local s, t = S[m.playerIndex], m.actionTimer
    local clip = "smash_" .. tostring(s.grip)
    if not BROLY_FRAMES[clip] then return set_mario_action(m, ACT_IDLE, 0) end
    play(m, clip)
    mario_set_forward_vel(m, 0)
    local off = walk_off(m)
    if off then return off end
    if t == 4 then say(m, "swing_heavy") end
    if t == 5 then speak(m, "finish") end
    if t == LANDS then
        local x, y, z = World.punch(m, m.faceAngle.y)
        if x then
            impact(x, y, z, true)
            Fx.rings(x, y, z, 30, 420, 9, 1)
            shake(x, y, z, true)
            if m.playerIndex == 0 then lines, shock, shock_at = 10, 6, { x = x, y = y, z = z } end
        end
        ground_break(m.pos.x, m.pos.y, m.pos.z, 1.1)
    end
    if t >= LANDS - 1 and t <= LANDS + 1 then          -- there may be others behind it
        s.struck = t == LANDS - 1 and {} or s.struck or {}
        local x, y, z = from_body(m, 0, 160, 230)
        strike(m, x, y, z, 170, s.struck, false, 3)
    end
    m.actionTimer = t + 1
    if t > LANDS + 5 and (m.input & INPUT_A_PRESSED) ~= 0 then return set_jump_from_landing(m) end
    if t > LANDS + 6 and (m.input & INPUT_NONZERO_ANALOG) ~= 0 then return set_mario_action(m, ACT_WALKING, 0) end
    if t >= BROLY_FRAMES[clip] - 1 then return set_mario_action(m, ACT_IDLE, 0) end
    return 0
end })

hook_mario_action(ACT_BROLY_AIR_CANNON, { every_frame = function(m)
    local s, t = S[m.playerIndex], m.actionTimer
    play(m, "air_cannon")
    turn(m, 0x700)
    mario_set_forward_vel(m, m.forwardVel * 0.92)
    m.vel.y = math.max(m.vel.y * 0.6, -3)
    local x, y, z = gather(m, s, "air_cannon", t, 0, 5)
    if t == 5 then
        fire(m, s, x, y, z, true)
        m.vel.y = 18
    end
    if perform_air_step(m, 0) == AIR_STEP_LANDED then
        drop_orb(s)
        return set_mario_action(m, ACT_FREEFALL_LAND, 0)
    end
    m.actionTimer = t + 1
    if t >= BROLY_FRAMES.air_cannon - 1 then
        return set_mario_action(m, s.flying and ACT_BROLY_FLIGHT or ACT_FREEFALL, 0)
    end
    return 0
end })

-- Power up: he roars, the flames rise, the green sphere swells around him, and letting go bursts it.
hook_mario_action(ACT_BROLY_POWER, { every_frame = function(m)
    local s, t = S[m.playerIndex], m.actionTimer
    local x, y, z = m.pos.x, m.pos.y, m.pos.z
    mario_set_forward_vel(m, 0)
    stationary_ground_step(m)
    if m.actionArg == 0 then
        play(m, "power")
        if t == 0 then hum(m) end
        if t == 2 or (t > 2 and (t - 2) % 45 == 0) then speak(m, "strain") end
        if t == 5 then
            ground_break(x, y, z, 2.1)
            say(m, "burst")
            shake(x, y, z, true)
            if m.playerIndex == 0 then lines = 12 end
            strike(m, x, y + 120, z, 420, nil, false, 2)
        end
        if t == 7 then s.lift = Fx.lift(x, y, z, 200) end
        -- The film bleaches the whole picture now and then while he strains.
        if t % 22 == 14 then light_up(x, y, z, 95) end
        if t == 17 then s.dome = Fx.orb(m, x, y + 285, z, 60) end
        if s.dome then s.dome.r = 60 + 285 * (1 - (1 - math.min(1, (t - 17) / 9)) ^ 3) end
        s.surge, s.charge = 300, math.min(1, s.charge + 1 / FILL)
        m.actionTimer = t + 1
        if (t >= 20 and not held(m, X_BUTTON)) or t > 150 then
            local r = s.dome and s.dome.r or 160
            if s.dome then s.dome.stop = true end
            if s.lift then s.lift.life = s.lift.t + 6 end
            s.dome, s.lift = nil, nil
            Fx.wave(m, x, y + 285, z, r, 1000)
            Fx.rings(x, y + 285, z, 200, 1500, 22, 3)
            light_up(x, y, z, 150)
            ground_break(x, y, z, 2.8)
            s.struck = {}
            strike(m, x, y + 120, z, 800, s.struck, true, 4)
            say(m, "blast")
            speak(m, "release")
            shake(x, y, z, true)
            m.actionArg, m.actionTimer = 1, 0
        end
        return 0
    end
    play(m, "power_end")
    if t < 3 and s.struck then strike(m, x, y + 120, z, 800, s.struck, true, 4) end
    if t == 22 then speak(m, "gloat", 0.5) end
    m.actionTimer = t + 1
    if t > 4 and (m.input & INPUT_A_PRESSED) ~= 0 then return set_jump_from_landing(m) end
    if t > 4 and (m.input & INPUT_NONZERO_ANALOG) ~= 0 then return set_mario_action(m, ACT_WALKING, 0) end
    if t >= BROLY_FRAMES.power_end - 1 then return set_mario_action(m, ACT_IDLE, 0) end
    return 0
end }, INT_PUNCH)

-- Flight. He goes where the stick says, up on A and down on Z, for as long as he likes: nothing runs out over a drop.
-- B rams: head down, fists flung back, straight through whatever is ahead (44:24).
local RAM, PLUNGE = 18, 14
hook_mario_action(ACT_BROLY_FLIGHT, { every_frame = function(m)
    local s, t = S[m.playerIndex], m.actionTimer
    local moving = (m.input & INPUT_NONZERO_ANALOG) ~= 0
    if t == 0 then s.ram, s.down, s.pitch, s.bank = 0, 0, 0, 0 end
    local ram = (s.ram or 0) > 0
    local now = ram and "ram" or moving and "dash" or "hover"
    if s.pose ~= now then
        s.pose = now
        m.actionState = 0xF0
    end
    play(m, now)
    s.flying = true
    local before = m.faceAngle.y
    if ram then
        s.ram = s.ram - 1
        turn(m, 0x300)
        mario_set_forward_vel(m, 150)
    elseif moving then
        turn(m, 0xB00)
        mario_set_forward_vel(m, approach_f32(m.forwardVel, (s.surge > 0 and 104 or 88) * m.intendedMag / 32, 9, 9))
    else
        mario_set_forward_vel(m, m.forwardVel * 0.8)
    end
    if not ram and t > 4 and pressed(m, B_BUTTON) then
        s.ram, s.struck = RAM, {}
        if not moving then m.forwardVel = 0 end
        say(m, "leap")
        speak(m, "blow", 0.6)
        ram = true
    end
    if not ram and pressed(m, Y_BUTTON) and s.cooldown == 0 then
        s.cooldown = 16
        return set_mario_action(m, ACT_BROLY_AIR_CANNON, 0)
    end
    local sink = held(m, Z_TRIG) and not held(m, A_BUTTON)
    s.down = sink and s.down + 1 or 0
    m.vel.y = approach_f32(m.vel.y, held(m, A_BUTTON) and 48 or sink and -58 or 0, 9, 9)
    local step = perform_air_step(m, 0)
    m.peakHeight = m.pos.y
    if step == AIR_STEP_LANDED then
        s.landed_at = m.pos.y
        return set_mario_action(m, s.down > PLUNGE and ACT_GROUND_POUND_LAND or moving and ACT_WALKING or ACT_FREEFALL_LAND, 0)
    end
    if ram then
        if s.ram % 4 == 0 then s.struck = {} end
        local x, y, z = from_body(m, 0, 210, 160)
        local o = strike(m, x, y - 60, z, 260, s.struck, false, 3)
        local door = World.door_ahead(m, x, y, z, 260)
        if door then World.break_door(m, door, m.pos.x, y, m.pos.z) end
        if o or door then
            impact(x, y, z, true)
            shake(x, y, z)
        end
        if World.big(o) then s.ram, m.forwardVel = 0, 0 end
        if step == AIR_STEP_HIT_WALL then
            into_wall(m, x, y, z)
            s.ram = 0
            mario_set_forward_vel(m, 0)
        end
        if m.playerIndex == 0 then lines = math.max(lines, 6) end
    end
    -- He leans the way he is going: nose up or down with the climb, over into a turn.
    local lean = moving and -m.vel.y * 90 or 0
    s.pitch = (s.pitch or 0) + (lean - (s.pitch or 0)) * 0.18
    s.bank = (s.bank or 0) + (math.max(-0x1600, math.min(0x1600, -s16(m.faceAngle.y - before) * 2.2)) - (s.bank or 0)) * 0.2
    local a = m.marioObj.header.gfx.angle
    a.x, a.z = math.floor(s.pitch), math.floor(s.bank)
    m.actionTimer = t + 1
    if t > 8 and pressed(m, X_BUTTON) then
        s.quit = true
        return set_mario_action(m, ACT_FREEFALL, 0)
    end
    return 0
end })

------------------------------------------------------------------------------------------------------------------------
-- Doors: he is far too big for them, so he moves through faster than the eye
------------------------------------------------------------------------------------------------------------------------

local function show(m, on)
    local g = m.marioObj.header.gfx.node
    g.flags = on and (g.flags | GRAPH_RENDER_ACTIVE) or (g.flags & ~GRAPH_RENDER_ACTIVE)
    S[m.playerIndex].hidden = not on
end
local function stand_at(m, x, z, y)
    local f = find_floor_height(x, y + 140, z)
    if f > -10000 and math.abs(f - y) <= 180 then
        m.pos.x, m.pos.y, m.pos.z = x, f, z
        return true
    end
end
local function through_door(m, s, o, yaw)
    local nx, nz = sins(yaw), coss(yaw)
    local past = math.max(0, math.min(180, (o.oPosX - s.x) * nx + (o.oPosZ - s.z) * nz))
    for _, d in ipairs({ 290, 250, 215, 180, 150 }) do
        if stand_at(m, s.x + nx * (past + d), s.z + nz * (past + d), o.oPosY) then return end
    end
    for _, side in ipairs({ 0, 68, -68 }) do
        for _, d in ipairs({ 230, 190, 150 }) do
            if stand_at(m, o.oPosX - nz * side + nx * d, o.oPosZ + nx * side + nz * d, o.oPosY) then return end
        end
    end
    m.pos.x, m.pos.z = o.oPosX + nx * 180, o.oPosZ + nz * 180
end
local function appear(m, s, t)
    if t == 0 then vanish(m, true) end
    s.thin = t < 10 and math.max(0.04, ((t - 4) / 5) ^ 2) or nil
    if t == 5 then
        show(m, true)
        speak(m, "arrive", 0.4)
        m.actionTimer, m.actionState = m.actionTimer, 0xF0
    end
    if t >= 5 then play(m, "land_hard") end
end

hook_mario_action(ACT_BROLY_DOOR, { every_frame = function(m)
    local s, o, t = S[m.playerIndex], m.usedObj, m.actionTimer
    local warp = (m.actionArg & 4) ~= 0
    local yaw = m.faceAngle.y
    if o then yaw = s16(o.oMoveAngleYaw + ((m.actionArg & 2) ~= 0 and 0x8000 or 0)) end
    m.vel.x, m.vel.y, m.vel.z = 0, 0, 0
    mario_set_forward_vel(m, 0)
    m.faceAngle.y = yaw
    m.marioObj.header.gfx.angle.y = yaw
    if t < 5 then
        play(m, "zip")
        if t == 1 then vanish(m) end
        s.thin = 1 - math.max(0, t - 1) / 3.2
    elseif t == 5 then
        s.thin = nil
        show(m, false)
    elseif warp then
        show(m, false)
        if t == 8 then level_trigger_warp(m, WARP_OP_WARP_DOOR) end
        if t >= 50 then
            show(m, true)
            s.door = 18
            return set_mario_action(m, ACT_IDLE, 0)
        end
    elseif t == 9 and o then
        through_door(m, s, o, yaw)
        if m.playerIndex == 0 and m.area and m.area.camera then soft_reset_camera(m.area.camera) end
    elseif t >= 11 then
        appear(m, s, t - 11)
        if t >= 22 then
            s.door = 20
            return set_mario_action(m, ACT_IDLE, 0)
        end
    end
    stop_and_set_height_to_floor(m)
    m.actionTimer = t + 1
    return 0
end })

hook_mario_action(ACT_BROLY_ARRIVE, { every_frame = function(m)
    local s, t = S[m.playerIndex], m.actionTimer
    m.vel.x, m.vel.y, m.vel.z = 0, 0, 0
    if t == 0 then
        for _, d in ipairs({ 200, 150, 100, 60 }) do
            if stand_at(m, m.pos.x + sins(m.faceAngle.y) * d, m.pos.z + coss(m.faceAngle.y) * d, m.pos.y) then break end
        end
        show(m, false)
    end
    stop_and_set_height_to_floor(m)
    if t >= 14 then appear(m, s, t - 14) end
    m.actionTimer = t + 1
    if t >= 25 then
        s.door = 20
        return set_mario_action(m, ACT_IDLE, 0)
    end
    return 0
end })

-- With the door gone there is nothing to vanish past: he goes through low and fast, and comes out still moving.
local THROUGH = 9
hook_mario_action(ACT_BROLY_CHARGE, { every_frame = function(m)
    local s, o, t = S[m.playerIndex], m.usedObj, m.actionTimer
    local warp = (m.actionArg & 4) ~= 0
    m.vel.x, m.vel.y, m.vel.z = 0, 0, 0
    if t == 0 then
        if not o then return set_mario_action(m, ACT_IDLE, 0) end
        local yaw = s16(o.oMoveAngleYaw + ((m.actionArg & 2) ~= 0 and 0x8000 or 0))
        local ax, ay, az = m.pos.x, m.pos.y, m.pos.z
        s.x, s.z = ax, az
        if warp then
            m.pos.x, m.pos.y, m.pos.z = o.oPosX + sins(yaw) * 130, o.oPosY, o.oPosZ + coss(yaw) * 130
        else
            through_door(m, s, o, yaw)
        end
        s.go = { ax, ay, az, m.pos.x, m.pos.y, m.pos.z, yaw }
        m.pos.x, m.pos.y, m.pos.z = ax, ay, az
        say(m, "leap")
        if m.playerIndex == 0 then lines = 8 end
    end
    local g = s.go
    if not g then return set_mario_action(m, ACT_IDLE, 0) end
    play(m, "dash")
    m.faceAngle.y = g[7]
    local k = math.min(1, (t + 1) / THROUGH)
    m.pos.x, m.pos.y, m.pos.z = g[1] + (g[4] - g[1]) * k, g[2] + (g[5] - g[2]) * k, g[3] + (g[6] - g[3]) * k
    vec3f_copy(m.marioObj.header.gfx.pos, m.pos)
    vec3s_set(m.marioObj.header.gfx.angle, 0, g[7], 0)
    if warp and t == 4 then level_trigger_warp(m, WARP_OP_WARP_DOOR) end
    if warp and k == 1 then show(m, false) end
    m.actionTimer = t + 1
    if not warp and k == 1 then
        s.go, s.door = nil, 20
        dust(m.pos.x, m.pos.y, m.pos.z, 3, 120, 1)
        if m.playerIndex == 0 and m.area and m.area.camera then soft_reset_camera(m.area.camera) end
        mario_set_forward_vel(m, 32)
        return set_mario_action(m, (m.input & INPUT_NONZERO_ANALOG) ~= 0 and ACT_WALKING or ACT_BRAKING, 0)
    elseif t >= 50 then
        s.go, s.door = nil, 18
        return set_mario_action(m, ACT_IDLE, 0)
    end
    return 0
end })

-- A ledge he can reach is a step up, not something to hang from.
local STEP_UP = 7
hook_mario_action(ACT_BROLY_VAULT, { every_frame = function(m)
    play(m, "leap")
    m.vel.x, m.vel.y, m.vel.z = 0, 0, 0
    m.actionTimer = m.actionTimer + 1
    if m.actionTimer >= STEP_UP then
        S[m.playerIndex].from = nil
        mario_set_forward_vel(m, 8)
        return set_mario_action(m, ACT_FREEFALL_LAND, 0)
    end
    return 0
end })
local function vaulting(m, s)
    local v, g = s.from, m.marioObj.header.gfx.pos
    if not v then return end
    local k = math.min(1, m.actionTimer / STEP_UP)
    local up, over = 1 - (1 - math.min(1, k * 1.35)) ^ 2, math.max(0, (k - 0.35) / 0.65)
    g.x, g.y, g.z = v.x + (m.pos.x - v.x) * over, v.y + (m.pos.y - v.y) * up + 40 * math.sin(k * math.pi), v.z + (m.pos.z - v.z) * over
end

------------------------------------------------------------------------------------------------------------------------
-- Always on while he is Broly: size, speed, doors, aura
------------------------------------------------------------------------------------------------------------------------

local OWN = {
    [ACT_BROLY_RUSH] = 1, [ACT_BROLY_LARIAT] = 1, [ACT_BROLY_CANNON] = 1, [ACT_BROLY_AIR_CANNON] = 1,
    [ACT_BROLY_POWER] = 1, [ACT_BROLY_FLIGHT] = 1, [ACT_BROLY_DOOR] = 1, [ACT_BROLY_ARRIVE] = 1, [ACT_BROLY_CHARGE] = 1, [ACT_BROLY_VAULT] = 1,
    [ACT_BROLY_GIANT] = 1, [ACT_BROLY_SEIZE] = 1, [ACT_BROLY_SMASH] = 1, [ACT_BROLY_TAUNT] = 1, [ACT_BROLY_BULL] = 1, [ACT_BROLY_HURL] = 1,
}
local JUMPS = {
    [ACT_JUMP] = 1, [ACT_DOUBLE_JUMP] = 1, [ACT_TRIPLE_JUMP] = 1, [ACT_BACKFLIP] = 1, [ACT_SIDE_FLIP] = 1, [ACT_LONG_JUMP] = 1,
    [ACT_WALL_KICK_AIR] = 1, [ACT_HOLD_JUMP] = 1, [ACT_STEEP_JUMP] = 1, [ACT_SPECIAL_TRIPLE_JUMP] = 1, [ACT_FLYING_TRIPLE_JUMP] = 1,
}

local WEIGHED = { [ACT_FREEFALL] = 1, [ACT_HOLD_FREEFALL] = 1, [ACT_JUMP_KICK] = 1 }
for a in pairs(JUMPS) do WEIGHED[a] = 1 end

-- Water does not slow him or drown him. He walks the bottom and flies through it, and throws it up going in or skimming over.
local function in_water(m, s)
    local top = m.waterLevel
    local wet = top > -10000 and m.pos.y < top - 60
    if s.wet ~= nil and wet ~= s.wet and math.abs(m.pos.y - top) < 400 and m.floorHeight < top - 200 then
        Fx.spray(m.pos.x, top, m.pos.z, 520)
        Fx.rings(m.pos.x, top + 20, m.pos.z, 60, 420, 14, 1)
        play_sound(SOUND_ACTION_UNKNOWN430, m.marioObj.header.gfx.cameraToObject)
    end
    s.wet = wet
    local over = m.pos.y - top
    if m.action == ACT_BROLY_FLIGHT and over > -60 and over < 260 and m.forwardVel > 45 and m.floorHeight < top and m.actionTimer % 2 == 0 then
        -- A wall of water either side of him, leaning out from his path as the viewer sees it.
        local l = gLakituState.pos
        local across = (l.x - m.pos.x) * coss(m.faceAngle.y) - (l.z - m.pos.z) * sins(m.faceAngle.y) > 0 and 1 or -1
        for side = -1, 1, 2 do
            local x, _, z = from_body(m, side * 120, 0, -90)
            Fx.spray(x, top, z, 215 - over * 0.35, side * across * 0.1)
        end
    end
end
-- However far he drops he lands on his feet, and from high up it is the ground that suffers.
local function falling(m, s)
    if (m.action & ACT_FLAG_AIR) ~= 0 then
        s.top = (m.action == ACT_BROLY_FLIGHT or m.vel.y > 0 or not s.top) and m.pos.y or math.max(s.top, m.pos.y)
        m.peakHeight = m.pos.y
    else
        if s.top and s.top - m.pos.y > 1300 and (m.action & ACT_FLAG_INVULNERABLE) == 0 and m.pos.y - m.floorHeight < 10 and m.action ~= ACT_GROUND_POUND_LAND then
            local n = m.floor and m.floor.normal
            if n then Fx.crater(m.pos.x, m.pos.y, m.pos.z, n.x, n.y, n.z, 230) end
            ground_break(m.pos.x, m.pos.y, m.pos.z, 1.8)
            say(m, "slam")
            shake(m.pos.x, m.pos.y, m.pos.z, true)
        end
        s.top = nil
    end
end
-- His feet as they come down, on the two frames of the run where they do. The film kicks up a little of the ground each time.
local STRIDES = { broly_run = 1, broly_charge = 1, broly_run_ball = 1, broly_run_throw = 1, broly_run_hold = 1 }
local function footfall(m, s, clip, frame)
    if STRIDES[clip] and (m.action & ACT_FLAG_AIR) == 0 then
        local foot = frame % 15 >= 8 and 2 or 1
        if s.foot ~= foot then
            local x, y, z = from_body(m, foot == 2 and 32 or -32, 0, 40)
            if s.foot then play_sound(SOUND_ACTION_TERRAIN_STEP + m.terrainSoundAddend, m.marioObj.header.gfx.cameraToObject) end
            if m.forwardVel > 28 and near(x, y, z, 3000) then Fx.dust(x, y + 8, z, clip == "broly_charge" and 62 or 36, 0) end
            s.foot = foot
        end
    else s.foot = nil end
end
hook_event(HOOK_BEFORE_MARIO_UPDATE, function(m)
    local s = S[m.playerIndex]
    s.was, s.faced = { x = m.pos.x, y = m.pos.y, z = m.pos.z }, m.faceAngle.y
end)

hook_event(HOOK_MARIO_UPDATE, function(m)
    local s = S[m.playerIndex]
    if s.door > 0 then s.door = s.door - 1 end
    if s.pass then
        s.passed = s.passed - 1
        if s.passed < 0 then
            s.pass.stop = true
            s.pass = nil
        end
    end
    s.awe = s.awe and s.awe > 0 and s.awe - 1 or nil
    s.numb = s.numb and s.numb > 1 and s.numb - 1 or nil
    s.charge = is_broly(m) and (m.action == ACT_BROLY_POWER and s.charge or math.max(0, s.charge - 1 / FADE)) or 0
    if s.hidden and m.action ~= ACT_BROLY_DOOR and m.action ~= ACT_BROLY_ARRIVE and m.action ~= ACT_BROLY_CHARGE then show(m, true) end
    if s.orb and m.action ~= ACT_BROLY_CANNON and m.action ~= ACT_BROLY_RUN_CANNON and m.action ~= ACT_BROLY_AIR_CANNON and m.action ~= ACT_BROLY_GIANT then drop_orb(s) end
    if m.action ~= ACT_BROLY_SEIZE and m.action ~= ACT_BROLY_SMASH and World.holds(m) then World.release(m) end
    if (s.dome or s.lift) and m.action ~= ACT_BROLY_POWER and m.action ~= ACT_BROLY_GIANT then
        if s.dome then s.dome.stop = true end
        if s.lift then s.lift.life = s.lift.t + 6 end
        s.dome, s.lift = nil, nil
    end
    if not is_broly(m) then return end
    -- The game lets go of him after six turns of the shocked clip. Mario's is six frames long and his is sixty, so count at Mario's pace.
    s.jolt = m.action == ACT_SHOCKED and s.jolt + 1 or 0
    if s.jolt > 1 and s.jolt % 6 == 1 then
        m.actionTimer = m.actionTimer + 1
        m.flags = m.flags | MARIO_METAL_SHOCK
    end
    if s.hidden or (m.action ~= ACT_BROLY_DOOR and m.action ~= ACT_BROLY_ARRIVE) then s.thin = nil end
    -- Instant Transmission draws his body out into one more upright line.
    if s.thin then
        local g = m.marioObj.header.gfx.scale
        g.x, g.y, g.z = math.max(0.04, s.thin), 1 + 0.35 * (1 - s.thin), math.max(0.04, s.thin)
    end
    -- His skeleton has joints Mario's does not, so an animation from elsewhere would twist him: give him his own instead.
    local playing = smlua_anim_util_get_current_animation_name(m.marioObj)
    if not playing or playing:sub(1, 6) ~= "broly_" then
        smlua_anim_util_set_animation(m.marioObj, BROLY_ANIMS[m.marioObj.header.gfx.animInfo.animID] or "broly_idle")
    end
    -- He bends and gets his hand under it, where Mario would throw a punch.
    s.reach = s.reach and s.reach > 0 and s.reach - 1 or nil
    if s.reach and (m.action == ACT_PUNCHING or m.action == ACT_MOVE_PUNCHING or (m.action == ACT_PICKING_UP and m.actionState == 0)) then
        smlua_anim_util_set_animation(m.marioObj, "broly_reach")
        mario_set_forward_vel(m, 0)
    elseif m.action ~= ACT_PICKING_UP then s.reach = nil end
    -- Mario's code hurries a clip along with his speed. Broly's keep the pace they have in his own game.
    local a = m.marioObj.header.gfx.animInfo
    local running = m.action == ACT_WALKING and playing == "broly_run"
    if a.animAccel ~= 0 then a.animAccel = running and math.floor(0x10000 * math.max(0.75, math.min(1.2, m.forwardVel / 32))) or 0x10000 end
    footfall(m, s, playing, a.animFrame)
    if m.action == ACT_WALKING and (m.input & INPUT_NONZERO_ANALOG) ~= 0 then      -- at twice Mario's speed Mario's turn is a bus's
        m.faceAngle.y = m.intendedYaw - approach_s32(s16(m.intendedYaw - m.faceAngle.y), 0, 0x700, 0x700)
    end
    s.aloft = (m.action & ACT_FLAG_AIR) ~= 0 and (s.aloft or 0) + 1 or 0
    if WEIGHED[m.action] and m.vel.y > -70 then m.vel.y = m.vel.y - (m.action == ACT_LONG_JUMP and 2 or 4) * WEIGHT end
    if s.k then m.vel.x, m.vel.z, s.k = m.vel.x / s.k, m.vel.z / s.k, nil end
    m.marioObj.hitboxHeight = (m.action & ACT_FLAG_SHORT_HITBOX) ~= 0 and 200 or 330
    m.marioObj.hitboxRadius = s.reach and 200 or 60
    if m.action == ACT_BROLY_VAULT then vaulting(m, s) end
    if (m.action & ACT_GROUP_MASK) == ACT_GROUP_SUBMERGED then set_mario_action(m, ACT_FREEFALL, 0) end     -- he was in the water as someone else
    in_water(m, s)
    falling(m, s)
    if m.action == ACT_HOLDING_BOWSER and math.abs(m.angleVel.y) > 0xA00 then       -- the floor smokes as he swings him
        s.swing = (s.swing or 0) + 1
        if s.swing % 5 == 0 then dust(m.pos.x, m.pos.y, m.pos.z, 3, 230, 1.1) end
        if m.playerIndex == 0 and math.abs(m.angleVel.y) > 0xE00 then lines = math.max(lines, 3) end
    end
    keep_aura(m, s)
end)

hook_event(HOOK_UPDATE, function()
    for i in pairs(humming) do
        local m = gMarioStates[i]
        if m.action ~= ACT_BROLY_POWER or m.actionArg ~= 0 or not gNetworkPlayers[i].connected or not is_broly(m) then quiet(i) end
    end
end)

-- An enemy he beats goes up in the film's smoke, not Mario's white puff.
local puffed = 0
local function by_broly(o)
    for i = 0, MAX_PLAYERS - 1 do
        local m = gMarioStates[i]
        if gNetworkPlayers[i].connected and is_broly(m) and (o.oPosX - m.pos.x) ^ 2 + (o.oPosY - m.pos.y) ^ 2 + (o.oPosZ - m.pos.z) ^ 2 < 1500 * 1500 then return true end
    end
end
-- It would show for one frame before the smoke takes its place.
hook_behavior(id_bhvWhitePuffExplosion, OBJ_LIST_UNIMPORTANT, false, function(o)
    if by_broly(o) then o.header.gfx.node.flags = o.header.gfx.node.flags | GRAPH_RENDER_INVISIBLE end
end, nil)
hook_event(HOOK_UPDATE, function()
    puffed = math.max(0, puffed - 1)
    local o = obj_get_first_with_behavior_id(id_bhvWhitePuffExplosion)
    while o do
        local after = obj_get_next_with_same_behavior_id(o)
        if by_broly(o) then
            if puffed == 0 then
                puffed = 6
                Fx.smoke(o.oPosX, o.oPosY, o.oPosZ, 120)
            end
            obj_mark_for_deletion(o)
        end
        o = after
    end
end)

-- He digs his heels in: a skid at his running speed went on for three of his own lengths.
local STOPS = { [ACT_BRAKING] = 1, [ACT_DECELERATING] = 1, [ACT_TURNING_AROUND] = 1, [ACT_FINISH_TURNING_AROUND] = 1, [ACT_BRAKING_STOP] = 1 }
hook_event(HOOK_BEFORE_PHYS_STEP, function(m, kind)
    if not is_broly(m) or OWN[m.action] or kind == STEP_TYPE_WATER then return end
    if (m.action & ACT_FLAG_SWIMMING) ~= 0 or m.action == ACT_FLYING or m.action == ACT_SHOT_FROM_CANNON or (m.action & ACT_FLAG_INVULNERABLE) ~= 0 then return end
    local k = kind == STEP_TYPE_GROUND and (STOPS[m.action] and 1.25 or GROUND_SPEED) or AIR_SPEED
    m.vel.x, m.vel.z = m.vel.x * k, m.vel.z * k
    S[m.playerIndex].k = (S[m.playerIndex].k or 1) * k
end)

hook_event(HOOK_ON_SET_MARIO_ACTION, function(m)
    if not is_broly(m) then return end
    -- Character Select shouts for these, so whatever he was saying ends here.
    if JUMPS[m.action] or m.action == ACT_GROUND_POUND or (not OWN[m.action] and ((m.action & ACT_FLAG_INVULNERABLE) ~= 0 or m.hurtCounter > 0)) then hush(m) end
    local s = S[m.playerIndex]
    -- His own splash and slabs stand in for the stock stars.
    if m.action == ACT_GROUND_POUND_LAND then m.particleFlags = m.particleFlags & ~(PARTICLE_MIST_CIRCLE | PARTICLE_HORIZONTAL_STAR) end
    if JUMPS[m.action] then
        m.vel.y = m.vel.y * (s.surge > 0 and JUMP * 1.1 or JUMP)
        if m.action ~= ACT_JUMP then dust(m.pos.x, m.pos.y, m.pos.z, 5, 150, 1) end
    end
    if m.action ~= ACT_BROLY_FLIGHT and m.action ~= ACT_BROLY_AIR_CANNON then s.flying, s.pose = false, nil end
end)

-- What he does not do, and what he does in its place. He flies, so he has no use for a pole, a ceiling, a shell, an owl or
-- Mario's wings. He does not swim, crawl, hang from ledges, get stuck in the ground, shiver or fall asleep.
local INSTEAD = {
    [ACT_FLYING] = ACT_BROLY_FLIGHT, [ACT_FLYING_TRIPLE_JUMP] = ACT_TRIPLE_JUMP,
    [ACT_START_CRAWLING] = ACT_WALKING, [ACT_CRAWLING] = ACT_WALKING, [ACT_LEDGE_CLIMB_DOWN] = ACT_FREEFALL,
    [ACT_HEAD_STUCK_IN_GROUND] = ACT_FREEFALL_LAND, [ACT_BUTT_STUCK_IN_GROUND] = ACT_FREEFALL_LAND, [ACT_FEET_STUCK_IN_GROUND] = ACT_FREEFALL_LAND,
    [ACT_DROWNING] = ACT_STANDING_DEATH, [ACT_WATER_DEATH] = ACT_STANDING_DEATH,
    [ACT_FORWARD_WATER_KB] = ACT_FORWARD_AIR_KB, [ACT_BACKWARD_WATER_KB] = ACT_BACKWARD_AIR_KB,
}
hook_event(HOOK_BEFORE_SET_MARIO_ACTION, function(m, action)
    if not is_broly(m) then return end
    local s = S[m.playerIndex]
    if action == ACT_PULLING_DOOR or action == ACT_PUSHING_DOOR or action == ACT_ENTERING_STAR_DOOR then
        if s.door > 0 then return 1 end
        s.x, s.z = m.pos.x, m.pos.z
        return World.broken(m.usedObj) and ACT_BROLY_CHARGE or ACT_BROLY_DOOR
    elseif action == ACT_WARP_DOOR_SPAWN then
        return ACT_BROLY_ARRIVE
    elseif action == ACT_LEDGE_GRAB then
        s.from = s.was
        return ACT_BROLY_VAULT
    elseif action == ACT_START_HANGING then
        return 1
    elseif action == ACT_START_SLEEPING or action == ACT_SHIVERING then
        m.actionState, m.actionTimer = 0, 0            -- or he would ask again for ever
        return 1
    elseif action == ACT_PUTTING_ON_CAP then           -- he has no cap to put on: the power is simply his
        m.flags = (m.flags & ~MARIO_CAP_IN_HAND) | MARIO_CAP_ON_HEAD
        return 1
    end
    if action == ACT_LEDGE_CLIMB_DOWN then m.faceAngle.y = s.faced or m.faceAngle.y end
    if INSTEAD[action] then return INSTEAD[action] end
    if (action & ACT_GROUP_MASK) == ACT_GROUP_SUBMERGED then return m.pos.y <= m.floorHeight + 20 and ACT_IDLE or ACT_FREEFALL end
end)
hook_event(HOOK_ALLOW_FORCE_WATER_ACTION, function(m) if is_broly(m) then return false end end)

-- Neither may stand inside the other.
local function keep_apart(m, o)
    local yaw, reach = atan2s(m.pos.z - o.oPosZ, m.pos.x - o.oPosX), o.hitboxRadius + 45
    if (m.pos.x - o.oPosX) ^ 2 + (m.pos.z - o.oPosZ) ^ 2 >= reach * reach then return end
    local x, z = o.oPosX + sins(yaw) * reach, o.oPosZ + coss(yaw) * reach
    local wall = BrolyRay(m.pos.x, m.pos.y + 100, m.pos.z, x - m.pos.x, 0, z - m.pos.z)
    if (not wall or not wall.surface) and find_floor_height(x, m.pos.y + 100, z) > m.pos.y - 200 then m.pos.x, m.pos.z = x, z end
end
-- While his ki is up small things do not hurt him: he walks through them as he walks out of the smoke in the film (55:16).
-- Each one costs him a little ki. Bosses still hurt.
local NEVER = INTERACT_POLE | INTERACT_HOOT | INTERACT_KOOPA_SHELL | INTERACT_WHIRLPOOL | INTERACT_CANNON_BASE
local BLOWS = INTERACT_BOUNCE_TOP | INTERACT_BOUNCE_TOP2 | INTERACT_HIT_FROM_BELOW | INTERACT_KOOPA | INTERACT_SPINY_WALKING | INTERACT_MR_BLIZZARD | INTERACT_BULLY | INTERACT_DAMAGE | INTERACT_CLAM_OR_BUBBA
local STINGS = INTERACT_FLAME | INTERACT_SNUFIT_BULLET | INTERACT_SHOCK | INTERACT_STRONG_WIND | INTERACT_TORNADO
local BOSS = { [id_bhvBowserBodyAnchor] = 1, [id_bhvBowser] = 1, [id_bhvWigglerHead] = 1, [id_bhvWigglerBody] = 1, [id_bhvEyerokHand] = 1, [id_bhvBigBully] = 1, [id_bhvBigBullyWithMinions] = 1, [id_bhvBigChillBully] = 1, [id_bhvBalconyBigBoo] = 1, [id_bhvGhostHuntBigBoo] = 1, [id_bhvMerryGoRoundBigBoo] = 1 }
hook_event(HOOK_ALLOW_INTERACT, function(m, o, kind)
    if not is_broly(m) then return end
    if kind & NEVER ~= 0 or World.caught(o) then return false end
    -- B is his fist, whoever is in front of him. A is for talking and reading.
    if kind & INTERACT_TEXT ~= 0 and (m.input & INPUT_B_PRESSED) ~= 0 then return false end
    -- A door that is no longer there cannot ask him for stars.
    if kind & (INTERACT_DOOR | INTERACT_WARP_DOOR) ~= 0 and World.broken(o) and World.lock(o) then
        if S[m.playerIndex].door == 0 and (m.action & ACT_FLAG_AIR) == 0 and (m.action & ACT_GROUP_MASK) ~= ACT_GROUP_CUTSCENE and m.forwardVel > 4 then go_through(m, S[m.playerIndex], o) end
        return false
    end
    if kind & INTERACT_GRABBABLE ~= 0 and o.oInteractionSubtype & INT_SUBTYPE_GRABS_MARIO ~= 0 then      -- nobody picks him up
        if m.action ~= ACT_PUNCHING and m.action ~= ACT_MOVE_PUNCHING then
            keep_apart(m, o)
            return false
        end
    end
    local s = S[m.playerIndex]
    if ki(m, s) <= 0 or m.playerIndex ~= 0 or BOSS[World.kind_of(o)] then return end
    if (m.action & ACT_GROUP_MASK) == ACT_GROUP_CUTSCENE then return end
    local cost
    if kind & STINGS ~= 0 then
        cost = 0.004                                   -- every frame he stands in it
    elseif kind & BLOWS ~= 0 then
        local above = (m.action & ACT_FLAG_AIR) ~= 0 and m.vel.y < 0 and m.pos.y > o.oPosY and m.action ~= ACT_BROLY_FLIGHT
        if (m.action & ACT_FLAG_ATTACKING) ~= 0 or above then return end       -- his own blow lands as it always does
        if o.oInteractStatus & INT_STATUS_INTERACTED ~= 0 then return false end
        cost = 0.05
        if kind & (INTERACT_DAMAGE | INTERACT_CLAM_OR_BUBBA) == 0 then
            World.hit(m, o, true, m.pos.x, m.pos.y, m.pos.z, 2)
            impact(o.oPosX, o.oPosY + 60, o.oPosZ)
        elseif s.numb then
            cost = 0
        end
        if kind & (INTERACT_DAMAGE | INTERACT_CLAM_OR_BUBBA) ~= 0 then s.numb = 15 end
    end
    if not cost then return end
    if (m.flags & MARIO_WING_CAP) == 0 then s.charge = math.max(0, s.charge - cost) end
    return false
end)

------------------------------------------------------------------------------------------------------------------------
-- The camera. The game frames everyone as if they stood as high as Mario. He is three times that.
------------------------------------------------------------------------------------------------------------------------

local pull, wide, grand = 0, 0, 0
local last = { x = 0, y = 0, z = 0 }
local function kept(l) last.x, last.y, last.z = l.pos.x, l.pos.y, l.pos.z end
-- As far along a line as nothing solid is in the way.
local function clear_to(x, y, z, dx, dy, dz)
    local ray = BrolyRay(x, y, z, dx, dy, dz)
    if not ray or not ray.surface then return 1 end
    local d = math.sqrt(dx * dx + dy * dy + dz * dz)
    local h = math.sqrt((ray.hitPos.x - x) ^ 2 + (ray.hitPos.y - y) ^ 2 + (ray.hitPos.z - z) ^ 2)
    return math.max(0.05, (h - 45) / d)
end
-- Never nearer him than this. Along its own line if there is room, or round him to where there is, or else the lens widens.
local swung = 0                                        -- which way round it went last time: it stays there while it can
local function back_off(l, g, want, share)
    local x, y, z = g.x, g.y + CHEST, g.z
    local dx, dy, dz = l.pos.x - x, l.pos.y - y, l.pos.z - z
    local flat = math.sqrt(dx * dx + dz * dz)
    local far = math.sqrt(flat * flat + dy * dy)
    if far >= want then
        swung = 0
        return want
    end
    local yaw = flat > 20 and atan2s(dz, dx) or s16(gMarioStates[0].faceAngle.y)
    local tilt = math.max(-0.05, math.min(0.45, far > 1 and dy / far or 0))
    local level = math.sqrt(1 - tilt * tilt)
    local best, room, side, bx, by, bz = -1, 0, 0, 0, 0, 0
    for i, turn in ipairs({ swung, 0, 0x1400, -0x1400, 0x2C00, -0x2C00, 0x5000, -0x5000 }) do
        local a = s16(yaw + turn)
        local vx, vy, vz = sins(a) * level * want, tilt * want, coss(a) * level * want
        local k = math.min(1, clear_to(x, y, z, vx, vy, vz))
        local worth = k - (i == 1 and 0 or 0.1 + math.abs(turn) / 0x20000)
        if worth > best then best, room, side, bx, by, bz = worth, k, turn, vx, vy, vz end
        if k > 0.92 then break end
    end
    swung = side
    l.pos.x, l.pos.y, l.pos.z = x + bx * room, y + by * room, z + bz * room
    l.focus.x, l.focus.y, l.focus.z = l.focus.x + (x - l.focus.x) * share, l.focus.y + (y - 30 - l.focus.y) * share, l.focus.z + (z - l.focus.z) * share
    return want * room
end
local function widen(shown, ease)
    wide = wide + (math.max(0, math.min(1, (1050 - shown) / 650)) * 24 - wide) * ease
    set_override_fov(wide > 0.5 and 45 + wide or 0)
end

-- Talking, taking a star, coming out of a painting: the game walks right up to where Mario's face would be, which is his shin.
local NOT_OF_HIM = { [CUTSCENE_ENTER_PAINTING] = 1, [CUTSCENE_ENTER_CANNON] = 1, [CUTSCENE_PREPARE_CANNON] = 1, [CUTSCENE_STAR_SPAWN] = 1, [CUTSCENE_RED_COIN_STAR_SPAWN] = 1, [CUTSCENE_ENDING] = 1, [CUTSCENE_CREDITS] = 1,
    [CUTSCENE_INTRO_PEACH] = 1, [CUTSCENE_ENTER_BOWSER_ARENA] = 1, [CUTSCENE_PALETTE_EDITOR] = 1, [CUTSCENE_CAP_SWITCH_PRESS] = 1 }
local function scene(m, l, c)
    if NOT_OF_HIM[c.cutscene] or S[0].hidden then return end
    local g = m.marioObj.header.gfx.pos
    widen(back_off(l, g, 1080, 0.85), 1)
end

-- In the air it is his own: behind him and a little above, turning after him, nearer the ground when he dives and never
-- under his feet. The C buttons or the right stick turn it, and it stays where it is put for a while.
local air = { w = 0, yaw = 0, tilt = 0.2, by_hand = 0, lift = 0 }
local function flying_camera(m, l, c)
    local on = S[0].flying and (m.action == ACT_BROLY_FLIGHT or m.action == ACT_BROLY_AIR_CANNON) and c.mode ~= CAMERA_MODE_NEWCAM
    if on and air.w == 0 then air.yaw, air.by_hand, air.lift, air.tilt = atan2s(l.pos.z - m.pos.z, l.pos.x - m.pos.x), 0, 0, 0.2 end
    air.w = math.max(0, math.min(1, air.w + (on and 0.07 or -0.09)))
    if air.w == 0 then return end
    local k = air.w * air.w * (3 - 2 * air.w)
    if on then
        local pad = m.controller
        local turn = math.abs(pad.extStickX) > 12 and pad.extStickX / 80 or ((pad.buttonDown & R_CBUTTONS) ~= 0 and 1 or 0) - ((pad.buttonDown & L_CBUTTONS) ~= 0 and 1 or 0)
        if turn ~= 0 then air.yaw, air.by_hand = s16(air.yaw + turn * 0x340), 50 else air.by_hand = math.max(0, air.by_hand - 1) end
        if math.abs(pad.extStickY) > 12 then air.lift, air.by_hand = math.max(-0.35, math.min(0.6, air.lift - pad.extStickY / 80 * 0.03)), 50 elseif air.by_hand == 0 then air.lift = air.lift * 0.94 end
        local behind = s16(m.faceAngle.y + 0x8000 - air.yaw)
        -- Coming straight at the picture he is let come; anything less and it swings round after him.
        if air.by_hand == 0 and m.forwardVel > 20 and math.abs(behind) < 0x7400 then air.yaw = s16(air.yaw + math.max(-0x2C0, math.min(0x2C0, behind * 0.055))) end
        air.tilt = air.tilt + (0.2 - m.vel.y / 58 * (m.vel.y > 0 and 0.05 or 0.32) - air.tilt) * 0.06
    end
    local g = m.marioObj.header.gfx.pos
    local x, y, z = g.x, g.y + CHEST + 60, g.z
    local up = math.max(0.1, math.min(0.85, air.tilt + air.lift))
    local far = 1420 + math.min(260, math.abs(m.forwardVel) * 1.8)
    local flat = math.sqrt(1 - up * up) * far
    local dx, dy, dz = sins(air.yaw) * flat, up * far, coss(air.yaw) * flat
    local room = math.min(1, clear_to(x, y, z, dx, dy, dz))
    local px, py, pz = x + dx * room, y + dy * room, z + dz * room
    l.pos.x, l.pos.y, l.pos.z = l.pos.x + (px - l.pos.x) * k, l.pos.y + (py - l.pos.y) * k, l.pos.z + (pz - l.pos.z) * k
    l.focus.x, l.focus.y, l.focus.z = l.focus.x + (x - l.focus.x) * k, l.focus.y + (y - l.focus.y) * k, l.focus.z + (z - l.focus.z) * k
    if on and air.w > 0.3 then c.yaw = air.yaw end      -- the stick means what the picture shows
    if air.w > 0.5 then widen(far * room, 0.2) end
end

-- It stands back far enough to hold all of him, unless a wall is in the way.
hook_event(HOOK_ON_PLAY_MODE_UPDATE, function()
    local m, l = gMarioStates[0], gLakituState
    local c = m.area and m.area.camera
    local his = c and is_broly(m) and not _G.charSelect.is_menu_open() and not camera_is_frozen() and c.mode ~= CAMERA_MODE_INSIDE_CANNON
    local on = his and c.cutscene == 0
    pull = on and math.min(1, pull + 0.08) or 0
    if pull == 0 and wide > 0 and not (his and c.cutscene ~= 0) then
        wide = 0
        set_override_fov(0)
    end
    -- A paused camera keeps what it was given, so leave it alone.
    if not his or (l.pos.x == last.x and l.pos.y == last.y and l.pos.z == last.z) then return end
    if c.cutscene ~= 0 then
        air.w = 0
        scene(m, l, c)
        return kept(l)
    end
    local rise = 135 * pull
    local s = S[0]
    local great = m.action == ACT_BROLY_GIANT and s.load or s.awe and 0.6 or 0      -- and stays back to see it land
    grand = grand + (great - grand) * (great > grand and 0.1 or 0.05)
    rise = rise + 330 * grand
    if c.mode == CAMERA_MODE_C_UP then
        l.pos.y, l.focus.y = l.pos.y + 250, l.focus.y + 250
        return kept(l)
    end
    local fx0, fy0, fz0 = l.focus.x, l.focus.y + rise, l.focus.z
    local k = 1 + 0.5 * pull + 0.75 * grand
    local dx, dy, dz = (l.pos.x - l.focus.x) * k, (l.pos.y - l.focus.y) * k * (1 - 0.6 * grand), (l.pos.z - l.focus.z) * k
    local ray = BrolyRay(fx0, fy0, fz0, dx, dy, dz)
    if ray and ray.surface then
        local hx, hy, hz = ray.hitPos.x - fx0, ray.hitPos.y - fy0, ray.hitPos.z - fz0
        local d = math.sqrt(dx * dx + dy * dy + dz * dz)
        local h = math.max(math.sqrt(hx * hx + hy * hy + hz * hz) - 40, math.min(d / k, 620))
        dx, dy, dz = dx * h / d, dy * h / d, dz * h / d
    end
    l.focus.y = fy0
    l.pos.x, l.pos.y, l.pos.z = fx0 + dx, fy0 + dy, fz0 + dz
    if grand > 0.02 then l.pos.y = math.max(l.pos.y, find_floor_height(l.pos.x, l.pos.y + 600, l.pos.z) + 160) end
    if air.w < 1 and (l.focus.x - m.pos.x) ^ 2 + (l.focus.z - m.pos.z) ^ 2 < 1200 * 1200 then back_off(l, m.marioObj.header.gfx.pos, 600, 0.5) end      -- he came down on top of it
    -- In a tight room the lens widens instead, so he still fits.
    if air.w <= 0.5 then widen(math.sqrt((l.pos.x - l.focus.x) ^ 2 + (l.pos.y - l.focus.y) ^ 2 + (l.pos.z - l.focus.z) ^ 2), 0.2) end
    flying_camera(m, l, c)
    if air.w > 0 then back_off(l, m.marioObj.header.gfx.pos, 680, air.w) end      -- or there is a wall at his back
    kept(l)
end)

-- The fist lands and the picture itself takes the blow: two drawings in cold blue, then one in plum with the cracks across it (55:55 to 55:57).
local function struck_picture(w, h)
    shock = shock - 1
    if shock >= 2 then djui_hud_set_color(18, 44, 118, 150) else djui_hud_set_color(196, 120, 214, 120) end
    djui_hud_render_rect(0, 0, w + 4, h + 4)
    if shock > 3 then return end
    local cx, cy, out = w * 0.5, h * 0.46, { x = 0, y = 0, z = 0 }
    if shock_at and djui_hud_world_pos_to_screen_pos(shock_at, out) then cx, cy = math.max(w * 0.1, math.min(w * 0.9, out.x)), math.max(h * 0.1, math.min(h * 0.9, out.y)) end
    djui_hud_set_color(240, 236, 255, 235)
    for i = 1, 9 do
        local a = (i + 0.7 * math.sin(i * 12.9)) / 9 * 6.2832
        local x, y, step = cx, cy, h * (0.10 + 0.05 * math.sin(i * 7.3))
        for j = 1, 7 do
            a = a + 0.55 * math.sin(i * 4.1 + j * 2.7)
            local nx, ny = x + math.cos(a) * step, y + math.sin(a) * step
            djui_hud_render_line(x, y, nx, ny, h / 260 * (1.5 - j * 0.14))
            if j % 3 == 1 then djui_hud_render_line(nx, ny, nx + math.cos(a + 0.9) * step * 0.8, ny + math.sin(a + 0.9) * step * 0.8, h / 520) end
            x, y, step = nx, ny, step * 1.18
        end
    end
end

-- The film's speed lines and its bleached flashes, over the player's own screen for the big moments only.
hook_event(HOOK_ON_HUD_RENDER_BEHIND, function()
    if lines <= 0 and flash <= 0 and shock <= 0 then return end
    djui_hud_set_resolution(RESOLUTION_DJUI)
    local w, h = djui_hud_get_screen_width(), djui_hud_get_screen_height()
    if flash > 0 then
        djui_hud_set_color(226, 255, 240, flash)
        djui_hud_render_rect(0, 0, w + 4, h + 4)
        flash = math.max(0, flash - 38)
    end
    if shock > 0 then struck_picture(w, h) end
    if lines <= 0 then return end
    local n, cx, cy, thick = 64, w / 2, h / 2, h / 300
    djui_hud_set_color(238, 250, 246, math.min(210, 60 + lines * 28))
    for i = 1, n do
        local a = (i + math.random() * 0.9) / n * 6.2832
        local ca, sa = math.cos(a) * w * 0.72, math.sin(a) * h * 0.72
        local near_in, size = 0.62 + 0.26 * math.random(), thick * (0.5 + 1.7 * math.random())
        -- Each one is a needle: hair thin toward the middle, thick at the edge.
        for k = 0, 2 do
            local u, v = near_in + (1 - near_in) * k / 3, near_in + (1 - near_in) * (k + 1) / 3
            djui_hud_render_line(cx + ca * u, cy + sa * u, cx + ca * v, cy + sa * v, size * (0.35 + 0.55 * k))
        end
    end
    lines = lines - 1
end)

------------------------------------------------------------------------------------------------------------------------
-- Moveset: Character Select turns these off with its Moveset option
------------------------------------------------------------------------------------------------------------------------

local GROUND = { [ACT_IDLE] = 1, [ACT_WALKING] = 1, [ACT_BRAKING] = 1, [ACT_DECELERATING] = 1, [ACT_CROUCHING] = 1, [ACT_PANTING] = 1, [ACT_BRAKING_STOP] = 1, [ACT_JUMP_LAND_STOP] = 1, [ACT_FREEFALL_LAND_STOP] = 1 }

local function moves(m)
    local s = S[m.playerIndex]
    if s.cooldown > 0 then s.cooldown = s.cooldown - 1 end
    if s.surge > 0 then s.surge = s.surge - 1 end

    if m.action == ACT_GROUND_POUND_LAND then
        if not s.slam then
            s.slam = true
            local n = m.floor and m.floor.normal            -- first, so the dust rolls over it
            if n and not m.floor.object then Fx.crater(m.pos.x, m.pos.y, m.pos.z, n.x, n.y, n.z, 300) end
            ground_break(m.pos.x, m.pos.y, m.pos.z, 2.6)
            Fx.rings(m.pos.x, m.pos.y + 60, m.pos.z, 80, 900, 16, 2)
            strike(m, m.pos.x, m.pos.y + 60, m.pos.z, 480, nil, false, 4)
            say(m, "slam")
            shake(m.pos.x, m.pos.y, m.pos.z, true)
            if m.playerIndex == 0 then lines = 9 end
        end
    else
        s.slam = false
    end

    -- The press that ends his flight must not start it again.
    if s.quit then
        s.quit = false
        return
    end
    local group = m.action & ACT_GROUP_MASK
    if (group ~= ACT_GROUP_STATIONARY and group ~= ACT_GROUP_MOVING and group ~= ACT_GROUP_AIRBORNE) or _G.charSelect.is_menu_open() then return end
    local air = (m.action & ACT_FLAG_AIR) ~= 0
    if m.heldObj then
        if air and pressed(m, B_BUTTON) and World.carried(m.heldObj) then set_mario_action(m, ACT_BROLY_HURL, 0) end
        return
    end
    local function take_off(up)
        say(m, "leap")
        speak(m, "fly")
        set_mario_action(m, ACT_BROLY_FLIGHT, 0)
        m.vel.y = up
    end
    if m.action == ACT_IDLE and pressed(m, U_JPAD) and not pressed(m, X_BUTTON | Y_BUTTON | B_BUTTON | A_BUTTON) then
        set_mario_action(m, ACT_BROLY_TAUNT, s.fold and 1 or 0)
        s.fold = not s.fold
    elseif pressed(m, Y_BUTTON) and s.cooldown == 0 and m.action ~= ACT_BROLY_AIR_CANNON then
        if m.action == ACT_WALKING and m.forwardVel > 12 then
            s.cooldown = 14
            set_mario_action(m, ACT_BROLY_RUN_CANNON, 0)
        elseif GROUND[m.action] then
            s.cooldown = 20
            set_mario_action(m, ACT_BROLY_CANNON, 0)
        elseif air and m.action ~= ACT_GROUND_POUND and m.action ~= ACT_BROLY_FLIGHT then
            s.cooldown = 24
            set_mario_action(m, ACT_BROLY_AIR_CANNON, 0)
        end
    elseif pressed(m, X_BUTTON) then
        if GROUND[m.action] then
            set_mario_action(m, ACT_BROLY_POWER, 0)
        elseif air and m.action ~= ACT_BROLY_FLIGHT and m.action ~= ACT_BROLY_AIR_CANNON then
            take_off(10)
        end
    -- A again in the air, and he stays there. Just above the ground it is only the next jump, pressed early.
    elseif pressed(m, A_BUTTON) and WEIGHED[m.action] and (s.aloft or 0) > 3 and not m.wall and (m.vel.y > 0 or m.pos.y - m.floorHeight > 200) then
        take_off(math.max(m.vel.y, 24))
    end
end

local function swap_moves(m, action)
    if action == ACT_DIVE or action == ACT_MOVE_PUNCHING or action == ACT_PUNCHING then
        local take = bowser_by_tail(m)
        if take then return take end
        if action ~= ACT_DIVE and m.forwardVel < 15 and m.playerIndex == 0 and not m.heldObj then
            local o = World.small(m, 430)
            if o then
                m.usedObj = o
                return ACT_BROLY_SEIZE
            end
        end
    end
    if (action == ACT_PLACING_DOWN or action == ACT_THROWING) and m.heldObj and World.carried(m.heldObj) then return ACT_BROLY_HURL end
    if action == ACT_DIVE or action == ACT_MOVE_PUNCHING or action == ACT_PUNCHING then
        local o = can_grab(m)
        if o then
            -- The game picks up only what touches Mario. His arm is longer than that, so he steps in to it.
            local dx, dz = o.oPosX - m.pos.x, o.oPosZ - m.pos.z
            local d, touch = math.sqrt(dx * dx + dz * dz), math.sqrt(BROLY_CARRY.aside ^ 2 + BROLY_CARRY.away ^ 2)
            m.faceAngle.y = s16(atan2s(dz, dx) - atan2s(BROLY_CARRY.away, BROLY_CARRY.aside))      -- where his palm goes under it
            S[m.playerIndex].reach = 14
            if m.playerIndex == 0 and d > 1 and o.hitboxRadius <= 150 then
                local x, z = o.oPosX - dx / d * touch, o.oPosZ - dz / d * touch
                local wall = BrolyRay(m.pos.x, m.pos.y + 100, m.pos.z, x - m.pos.x, 0, z - m.pos.z)
                if not (wall and wall.surface) and math.abs(find_floor_height(x, m.pos.y + 100, z) - m.pos.y) < 80 then m.pos.x, m.pos.z = x, z end
            end
            return
        end
    end
    if action == ACT_DIVE and (m.action & ACT_FLAG_AIR) == 0 then return ACT_BROLY_LARIAT end
    if action == ACT_MOVE_PUNCHING then return m.forwardVel >= 15 and ACT_BROLY_LARIAT or ACT_BROLY_RUSH end
    if action == ACT_PUNCHING and m.action ~= ACT_CROUCHING then return ACT_BROLY_RUSH end
end

------------------------------------------------------------------------------------------------------------------------
-- Character Select
------------------------------------------------------------------------------------------------------------------------

local ART = {
    { [PANTS] = "DCE6FF", [SHIRT] = "C8263C", [GLOVES] = "9E8D2A", [SHOES] = "9E8D2A", [HAIR] = "EEFF78", [SKIN] = "F5CAA0", [CAP] = "B8FF4A", [EMBLEM] = "1420B8" },
    { [PANTS] = "E8F2E8", [SHIRT] = "8A2864", [GLOVES] = "9A882A", [SHOES] = "9A882A", [HAIR] = "EEFF78", [SKIN] = "DEC6B0", [CAP] = "48E67A", [EMBLEM] = "1A8842" },
}

hook_event(HOOK_ON_MODS_LOADED, function()
    local CS = _G.charSelect
    BROLY_ANIMS[CS.CS_ANIM_MENU] = "broly_win"
    local about = "B: Rush, Grab, or Lariat. Hold B on the Run: Charge. Y: Ki Blast, Hold for the Giant Ball. X: Power Up. A in the Air: Fly. Z in the Air: Slam."
    charNum = CS.character_add("Broly", about, "Super64app", "B8FF4A", MODELS[1], CT_MARIO, get_texture_info("broly_icon"), 2.75)
    CS.character_add_costume(charNum, "Broly (2P)", about, "Super64app", "C44AB8", MODELS[2], CT_MARIO, get_texture_info("broly_2p_icon"), 2.75)
    CS.character_add_costume(charNum, "Broly (Damaged)", about, "Super64app", "B8FF4A", MODELS[3], CT_MARIO, get_texture_info("broly_dmg_icon"), 2.75)
    for i, model in ipairs(MODELS) do
        CS.character_add_palette_preset(model, ART[i == 2 and 2 or 1])
        CS.character_add_animations(model, BROLY_ANIMS)
        CS.character_add_voice(model, stock_voice())
    end
    CS.character_hook_moveset(charNum, HOOK_MARIO_UPDATE, moves)
    CS.character_hook_moveset(charNum, HOOK_BEFORE_SET_MARIO_ACTION, swap_moves)
    CS.character_set_category(charNum, "Dragon Ball")
    CS.credit_add(MOD_NAME, "Super64app", "Broly")
end)

hook_mod_menu_checkbox("Japanese Voice", lang == "ja", function(_, on)
    lang = on and "ja" or "en"
    mod_storage_save_bool("japanese", on)
    if charNum then for _, model in ipairs(MODELS) do _G.charSelect.character_add_voice(model, stock_voice()) end end
end)

_G.brolyAnims, _G.brolyFx, _G.brolyWorld, _G.BROLY_CARRY_AT = BROLY_ANIMS, BrolyFx, BrolyWorld, BROLY_CARRY
-- For testing: his ki, and whether the aura is lit.
_G.brolyKi = function(i, v) if v then S[i].charge = v end return S[i].charge, S[i].aura ~= nil and not S[i].aura.gone end
_G.brolyActions = { rush = ACT_BROLY_RUSH, lariat = ACT_BROLY_LARIAT, cannon = ACT_BROLY_CANNON, airCannon = ACT_BROLY_AIR_CANNON, power = ACT_BROLY_POWER, flight = ACT_BROLY_FLIGHT, door = ACT_BROLY_DOOR, arrive = ACT_BROLY_ARRIVE, charge = ACT_BROLY_CHARGE, vault = ACT_BROLY_VAULT, giant = ACT_BROLY_GIANT, seize = ACT_BROLY_SEIZE, smash = ACT_BROLY_SMASH, bull = ACT_BROLY_BULL, runCannon = ACT_BROLY_RUN_CANNON, hurl = ACT_BROLY_HURL }
