-- Broly's effects, worked out live as triangles: no pictures. Shapes, colors, order and timing follow Movie 8
-- (aura 48:16, dome 48:19, ball and gold rings 36:45, blast 48:35, clouds 38:38 and 47:45, spiked aura 38:46).
-- Like the film they are redrawn on twos: a new drawing every second frame.

local sin, cos, floor, min, max, abs, sqrt, random, pi = math.sin, math.cos, math.floor, math.min, math.max, math.abs, math.sqrt, math.random, math.pi
local TAU = pi * 2
local function hash(i, j) local v = sin(i * 12.9898 + (j or 0) * 78.233) * 43758.5453 return v - floor(v) end
local function mix(a, b, u) return a + (b - a) * u end
local function clamp(u) return u < 0 and 0 or u > 1 and 1 or u end
local function out_ease(u) u = 1 - clamp(u) return 1 - u * u * u end

-- What a line runs into. The game's own test looks only in the square of the map the line starts in unless told to look
-- closer, and gives back one record it writes over next time, so a wall just past the edge was missed.
function BrolyRay(x, y, z, dx, dy, dz)
    local flat = max(abs(dx), abs(dz))
    local looks = flat > .01 and 1024 / flat * (4 + flat // 400) or 3
    local r = collision_find_surface_on_ray(x, y, z, dx, dy, dz, looks)
    if r and r.surface then return { surface = r.surface, hitPos = { x = r.hitPos.x, y = r.hitPos.y, z = r.hitPos.z } } end
end

------------------------------------------------------------------------------------------------------------------------
-- Sheets
------------------------------------------------------------------------------------------------------------------------

-- wide and small are loose triangles. fire and puff are fans, a middle and 31 points round it, for shapes with a painted edge.
local SIZE = { wide = 6000, small = 1680, fire = 184 * 32, puff = 74 * 32 }
local pool = { wide = {}, small = {}, fire = {}, puff = {} }
for kind, n in pairs({ wide = 18, small = 28, fire = 4, puff = 20 }) do
    for i = 0, n - 1 do
        local name = "broly_" .. kind .. i
        pool[kind][i + 1] = { name = name, model = smlua_model_util_get_id(name .. "_geo"), size = SIZE[kind], used = 0 }
    end
end
local TONE                                         -- the paint each fan holds already, so it is only changed when it must be
local LOW = 0                                       -- how far what is near the ground leans toward the viewer, so it is not lost in it
local P, N, CAP                                    -- the corners being drawn on, how many so far, and the limit
local function corner(x, y, z, r, g, b, a)
    N = N + 1
    a = a < 0 and 0 or a > 255 and 255 or a
    local v = P[N]
    if LOW ~= 0 and y < 110 then z = z + LOW * min(1, (110 - y) / 110) end
    v.x, v.y, v.z, v.r, v.g, v.b, v.a = x, y, z, r, g, b, a
end
local function tri(x1, y1, a1, x2, y2, a2, x3, y3, a3, c)
    if N + 3 > CAP then return end
    local r, g, b = c[1], c[2], c[3]
    corner(x1, y1, 0, r, g, b, a1) corner(x2, y2, 0, r, g, b, a2) corner(x3, y3, 0, r, g, b, a3)
end
-- Two edges, each with its own color and strength: every soft fade in the film is one of these.
local function band(x1, y1, x2, y2, c, a, x3, y3, x4, y4, d, e)
    if N + 6 > CAP then return end
    local r, g, b, s, t, u = c[1], c[2], c[3], d[1], d[2], d[3]
    corner(x1, y1, 0, r, g, b, a) corner(x2, y2, 0, r, g, b, a) corner(x3, y3, 0, s, t, u, e)
    corner(x2, y2, 0, r, g, b, a) corner(x4, y4, 0, s, t, u, e) corner(x3, y3, 0, s, t, u, e)
end
-- A hair of flame: comes in clear, swells, and ends in a point.
local function lick(x0, y0, x1, y1, x2, y2, x3, y3, w, c, a, tip)
    local dx, dy = x3 - x0, y3 - y0
    local d = max(1, sqrt(dx * dx + dy * dy))
    local nx, ny = -dy / d * w, dx / d * w
    band(x0 - nx * .5, y0 - ny * .5, x0 + nx * .5, y0 + ny * .5, c, 0, x1 - nx, y1 - ny, x1 + nx, y1 + ny, c, a)
    band(x1 - nx, y1 - ny, x1 + nx, y1 + ny, c, a, x2 - nx * .62, y2 - ny * .62, x2 + nx * .62, y2 + ny * .62, tip, a)
    tri(x2 - nx * .62, y2 - ny * .62, a, x2 + nx * .62, y2 + ny * .62, a, x3, y3, a, tip)
end
local function ring(x, y, r0, c0, a0, r1, c1, a1, n, squash)
    local px, py = 1, 0
    squash = squash or 1
    for i = 1, n do
        local t = i / n * TAU
        local qx, qy = cos(t), sin(t) * squash
        if r0 <= 0 then
            if N + 3 <= CAP then
                corner(x, y, 0, c0[1], c0[2], c0[3], a0) corner(x + px * r1, y + py * r1, 0, c1[1], c1[2], c1[3], a1) corner(x + qx * r1, y + qy * r1, 0, c1[1], c1[2], c1[3], a1)
            end
        else
            band(x + px * r0, y + py * r0, x + qx * r0, y + qy * r0, c0, a0, x + px * r1, y + py * r1, x + qx * r1, y + qy * r1, c1, a1)
        end
        px, py = qx, qy
    end
end

local live = {}
local function finish(o, e)
    live[o._pointer] = nil
    e.sheet.owner = nil
    e.gone = true
    obj_mark_for_deletion(o)
end
local function sheet_init(o)
    o.oFlags = OBJ_FLAG_UPDATE_GFX_POS_AND_ANGLE
    o.oFaceAnglePitch, o.oFaceAngleYaw, o.oFaceAngleRoll = 0, 0, 0       -- or it would be turned the way he faces when he makes it
end
local function sheet_loop(o)
    local e = live[o._pointer]
    if not e then obj_mark_for_deletion(o) return end
    if e.stop or e.t >= e.life then finish(o, e) return end
    if e.follow then e.follow(o, e) end
    if e.gone then return end
    if e.x then o.oPosX, o.oPosY, o.oPosZ = e.x, e.y, e.z end
    if e.stand == 2 and not e.flat then
        local l = gLakituState.pos
        o.oFaceAngleYaw = atan2s(l.z - o.oPosZ, l.x - o.oPosX)
    end
    if e.t >= 0 and e.t % e.twos == 0 then
        local s = e.sheet
        if not s.p then
            local v = vtx_get_from_name(s.name .. "_v")
            s.p = {}
            for i = 1, s.size do s.p[i] = vtx_get_vertex(v, i - 1) end
        end
        P, N, CAP = s.p, 0, s.size
        if not s.tone then s.tone = {} end
        TONE = s.tone
        e.draw(e, e.t, e.t / e.life, e.t // e.twos)
        for i = N + 1, s.used do local v = P[i] v.x, v.y, v.z, v.a = 0, 0, 0, 0 end
        for i = N, s.used, 32 do s.tone[i] = nil end
        s.used = N
    end
    if e.drawn_r then e.scale = e.r / e.drawn_r end    -- a ball between two drawings
    if e.t >= 0 then obj_scale(o, e.scale or 1) end
    e.t = e.t + 1
end
local id_sheet = hook_behavior(nil, OBJ_LIST_UNIMPORTANT, true, sheet_init, sheet_loop, "bhvBrolySheet")

-- stand: 0 faces the viewer, 1 solid in the world, 2 upright and turned to the viewer
local function draw(kind, stand, x, y, z, life, f, e)
    for _, s in ipairs(pool[kind]) do
        if not s.owner then
            e = e or {}
            e.sheet, e.stand, e.life, e.draw, e.t, e.twos, e.x, e.y, e.z = s, stand, life, f, -(e.wait or 0), e.twos or 2, x, y, z
            e.seed = random(1, 9999)
            local o = spawn_non_sync_object(id_sheet, s.model, x, y, z, function(o)
                o.oAnimState = stand
                obj_scale(o, 0)
            end)
            if not o then e.gone = true return e end
            s.owner = e
            live[o._pointer] = e
            return e
        end
    end
    return { gone = true, sheet = {} }
end
-- A warp throws every object away, and the sheets come back with them.
local function clear()
    live = {}
    for _, list in pairs(pool) do for _, s in ipairs(list) do if s.owner then s.owner.gone, s.owner = true, nil end end end
end
hook_event(HOOK_ON_WARP, clear)
hook_event(HOOK_ON_LEVEL_INIT, clear)

------------------------------------------------------------------------------------------------------------------------
-- Colors, read off the film
------------------------------------------------------------------------------------------------------------------------

local WHITE, MINT, CYAN, GREEN = { 236, 255, 250 }, { 176, 255, 236 }, { 24, 246, 200 }, { 14, 176, 92 }
local GOLD, LEAF = { 206, 196, 84 }, { 118, 206, 78 }
local RIM, TIP, VEIL, PALE = { 196, 218, 44 }, { 220, 240, 78 }, { 206, 224, 142 }, { 246, 252, 170 }
local INK = { 26, 18, 34 }

------------------------------------------------------------------------------------------------------------------------
-- The aura: light wrapped round him as he really stands, joint by joint, in every pose. The outline is worked out afresh for
-- each drawing from where his limbs are, then swept up into flame, or back along the way he came when he moves.
------------------------------------------------------------------------------------------------------------------------

-- How thick he is at each joint, and which joints are joined to the one they hang on by a limb.
local THICK = { node_2 = 70, node_3 = 78, node_8 = 60, node_9 = 62, node_10 = 50, node_11 = 42, node_12 = 60, node_13 = 62, node_14 = 50, node_15 = 42, node_16 = 86, node_17 = 96,
    node_18 = 70, node_19 = 70, node_20 = 56, node_21 = 48, node_32 = 70, node_33 = 70, node_34 = 56, node_35 = 48, node_46 = 60, node_47 = 60 }
local ENDS = { node_47 = { 0, 72, -8, 86 }, node_11 = { 0, -30, 40, 38 }, node_15 = { 0, -30, 40, 38 }, node_21 = { -34, 0, 0, 44 }, node_35 = { 34, 0, 0, 44 } }     -- hair, toes, fists
local CX, CY, CR, COUNT = {}, {}, {}, 0
local function lump(x, y, r) COUNT = COUNT + 1 CX[COUNT], CY[COUNT], CR[COUNT] = x, y, r end
-- His joints, laid flat on the sheet: across the picture, and up.
local function silhouette(m, dx, dz)
    COUNT = 0
    local spots, turns, turned_by = BrolyPose(m)
    if not spots then return end
    local g = m.marioObj.header.gfx
    local sx, cx, sy, cy, sz, cz = sins(g.angle.x), coss(g.angle.x), sins(g.angle.y), coss(g.angle.y), sins(g.angle.z), coss(g.angle.z)
    local function flat(x, y, z)
        x, y = x * cz - y * sz, x * sz + y * cz
        y, z = y * cx - z * sx, y * sx + z * cx
        x, z = x * cy + z * sy, z * cy - x * sy
        return x * dz - z * dx, y
    end
    for k, b in ipairs(BROLY_BONES) do
        local p, r = spots[k], THICK[b[6]] or 50
        local x, y = flat(p[1], p[2], p[3])
        lump(x, y, r)
        if b[2] > 0 then                                  -- halfway along the limb as well
            local q = spots[b[2]]
            local x2, y2 = flat(q[1], q[2], q[3])
            lump((x + x2) / 2, (y + y2) / 2, (r + (THICK[BROLY_BONES[b[2]][6]] or 50)) / 2)
        end
        local far = ENDS[b[6]]
        if far then
            local q = turns[k]
            local ox, oy, oz = turned_by(q[1], q[2], q[3], q[4], far[1], far[2], far[3])
            x, y = flat(p[1] + ox, p[2] + oy, p[3] + oz)
            lump(x, y, far[4])
        end
    end
    return true
end

local ROWS = 34
-- The outline in the flame's own directions: along (fx, fy), and across it. Left and right edge at each row, from its foot to its tip.
local function wrap(e, margin, under, over, steep, reach)
    local fx, fy = e.fx, e.fy
    local low, high, axis, top = 1e9, -1e9, 0, -1e9
    local S, T = e.S, e.T
    for i = 1, COUNT do
        local s, t, r = CX[i] * fx + CY[i] * fy, CX[i] * fy - CY[i] * fx, CR[i] + margin
        S[i], T[i] = s, t
        low, high = min(low, s - r), max(high, s + r)
        if s + r > top then top, axis = s + r, t end
    end
    if over then high = high + over else                      -- as high as it takes for both sides to meet in one point
        high = top + 40
        for i = 1, COUNT do high = max(high, S[i] + min(reach, (abs(T[i] - axis) + CR[i] + margin) / steep)) end
    end
    if e.floor then low = max(low, -18) end          -- on the ground it spreads there instead of sinking in
    local L, R, step = e.L, e.R, (high - low) / (ROWS - 1)
    for j = 1, ROWS do
        local s, l, r = low + (j - 1) * step, 1e9, -1e9
        for i = 1, COUNT do
            local d, q = s - S[i], CR[i] + margin
            if d < q and d > -q then
                local h = sqrt(q * q - d * d)
                if T[i] - h < l then l = T[i] - h end
                if T[i] + h > r then r = T[i] + h end
            end
        end
        L[j], R[j] = l, r
    end
    -- Nothing in it is a step: from every limb it runs in gently below and is drawn to a tip above.
    local fall = under * step
    for j = ROWS - 1, 1, -1 do L[j], R[j] = min(L[j], L[j + 1] + fall), max(R[j], R[j + 1] - fall) end
    local mid = axis
    local sl, sr = steep, steep
    for j = 2, ROWS do
        sl, sr = max(sl, (mid - L[j]) / reach), max(sr, (R[j] - mid) / reach)
        L[j] = min(L[j], min(mid, L[j - 1] + sl * step))
        R[j] = max(R[j], max(mid, R[j - 1] - sr * step))
    end
    -- Both ends close: a point above, a round foot below when he is off the ground.
    for j = 1, 9 do
        local a = ROWS + 1 - j
        if over then
            local w = ((j - 1) / 8) ^ .8
            L[a], R[a] = mid + (L[a] - mid) * w, mid + (R[a] - mid) * w
        end
        if not e.floor and j < 6 then
            local c, q = (L[j] + R[j]) / 2, sqrt(1 - ((6 - j) / 5) ^ 2)
            L[j], R[j] = c + (L[j] - c) * q, c + (R[j] - c) * q
        end
    end
    e.low, e.step = low, step
    for j = 1, ROWS do e.C[j] = max(mix(L[j], R[j], .3), min(mix(L[j], R[j], .7), axis)) end      -- its heart at each height
end
local function place(e, s, t) return s * e.fx + t * e.fy, s * e.fy - t * e.fx end
-- Along one side from the foot to the tip: the corner points and how far along each is, for hairs and blades to grow out of.
local function trace(e, side)
    local X, Y, D = side > 0 and e.RX or e.LX, side > 0 and e.RY or e.LY, side > 0 and e.RD or e.LD
    local far = 0
    for j = 1, ROWS do
        X[j], Y[j] = place(e, e.low + (j - 1) * e.step, side > 0 and e.R[j] or e.L[j])
        if j > 1 then far = far + sqrt((X[j] - X[j - 1]) ^ 2 + (Y[j] - Y[j - 1]) ^ 2) end
        D[j] = far
    end
    return X, Y, D, far
end
local function along(X, Y, D, far, u)              -- a point on the outline and the way it climbs there
    local s = clamp(u) * far
    local i = 2
    while i < ROWS and D[i] < s do i = i + 1 end
    local d = max(.01, D[i] - D[i - 1])
    local k = (s - D[i - 1]) / d
    return mix(X[i - 1], X[i], k), mix(Y[i - 1], Y[i], k), (X[i] - X[i - 1]) / d, (Y[i] - Y[i - 1]) / d
end


local HAIRS = 40
local WAS, NOW = {}, {}
local function column(i, x, y) NOW[i * 2 - 1], NOW[i * 2] = x, y end
-- On the ground his light melts into it: a row's strength where the last column was drawn, and where this one is.
local FOOT_WAS, FOOT_NOW = 1, 1
local function strip(i, c, a, j, g, b)
    if FOOT_WAS >= 1 and FOOT_NOW >= 1 then band(WAS[i * 2 - 1], WAS[i * 2], NOW[i * 2 - 1], NOW[i * 2], c, a, WAS[j * 2 - 1], WAS[j * 2], NOW[j * 2 - 1], NOW[j * 2], g, b) return end
    if N + 6 > CAP then return end
    local x1, y1, x2, y2, x3, y3, x4, y4 = WAS[i * 2 - 1], WAS[i * 2], NOW[i * 2 - 1], NOW[i * 2], WAS[j * 2 - 1], WAS[j * 2], NOW[j * 2 - 1], NOW[j * 2]
    corner(x1, y1, 0, c[1], c[2], c[3], a * FOOT_WAS) corner(x2, y2, 0, c[1], c[2], c[3], a * FOOT_NOW) corner(x3, y3, 0, g[1], g[2], g[3], b * FOOT_WAS)
    corner(x2, y2, 0, c[1], c[2], c[3], a * FOOT_NOW) corner(x4, y4, 0, g[1], g[2], g[3], b * FOOT_NOW) corner(x3, y3, 0, g[1], g[2], g[3], b * FOOT_WAS)
end
local function footing_row(e, j) FOOT_WAS, FOOT_NOW = e.floor and min(1, max(0, j - 2) / 7) or 1, e.floor and min(1, (j - 1) / 7) or 1 end
-- Hairs of flame riding up both sides: each stretches and dies, and another starts lower down.
local function hairs(e, t, d, n, k, size, last)
    for side = -1, 1, 2 do
        local X, Y, D, far = trace(e, side)
        for i = 1, n do
            local id = i + (side > 0 and 100 or 0) + e.seed
            local age = t * (0.045 + 0.03 * hash(id, 1)) + hash(id, 2)
            local cycle = floor(age)
            local a = age - cycle
            local at = (i - 0.6 + hash(id, cycle)) / n + a * 0.085
            if at < last then
                local x, y, tx, ty = along(X, Y, D, far, at)
                local long = size * (34 + 92 * hash(id, cycle + 7) ^ 1.7) * sin(min(1, a * 1.25 + .16) * pi * .86) * (at > .9 and 1.35 or 1)
                local nx, ny = ty * side, -tx * side          -- straight out of the outline
                local lean = (0.42 + 0.26 * hash(id, cycle + 3)) * (1 - clamp(at) ^ 5)
                local vx, vy = tx * .8 + nx * lean + e.fx * .32, ty * .8 + ny * lean + e.fy * .32
                local v = 1 / max(.01, sqrt(vx * vx + vy * vy))
                vx, vy = vx * v, vy * v
                local w = 7 + 9 * hash(id, cycle + 5)
                local sway = 7 * sin(d * .9 + i)
                local tone = hash(id, cycle + 11)
                local c, tip = tone < .3 and { 172, 198, 30 } or RIM, tone > .78 and PALE or TIP
                x, y = x - nx * 6, y - ny * 6
                lick(x - nx * 50 - vx * 34, y - ny * 50 - vy * 34, x, y, x + vx * long * .5 + ny * sway * .3, y + vy * long * .5 - nx * sway * .3,
                    x + vx * long * .98 + ny * sway, y + vy * long * .98 - nx * sway, w, c, (150 + 70 * tone) * k, tip)
            end
        end
    end
end
-- Standing at full power (48:16): a see-through body of light in front of him, thick at the rim, combed upward into hundreds of hairs.
local function flame(e, t, u, d)
    local k = e.power
    wrap(e, 10 + 20 * e.full, 1.1, nil, .5 + 1.1 * (1 - e.full), 90 + 210 * e.full)      -- lower and closer as his ki runs down
    local top = 1 + (ROWS - 1) * e.rise                      -- it climbs him from the feet
    for side = -1, 1, 2 do
        local edge = side > 0 and e.R or e.L
        for j = 1, ROWS do
            if j - 1 < top then
                local s = e.low + (min(j, top) - 1) * e.step
                local mid = e.C[j]
                local out = mix(mid, edge[j], .97 + .035 * sin(s * .045 + d * 1.1 + side))
                local inner = j < 10 and mix(mid, edge[j], .3 * (1 - (j - 1) / 9)) or mid      -- open between his feet
                column(1, place(e, s, inner)) column(2, place(e, s, mix(inner, out, .52))) column(3, place(e, s, out))
                footing_row(e, j)
                if j > 1 then
                    strip(1, VEIL, (j < 10 and 80 or 40) * k, 2, VEIL, 58 * k)
                    strip(2, VEIL, 58 * k, 3, RIM, 176 * k)
                end
                WAS, NOW = NOW, WAS
            end
        end
    end
    hairs(e, t, d, HAIRS, k, .35 + .65 * e.full, .985 * e.rise)
end
-- Up close (37:30, 37:32) there are no blades at all: his ki is brushed on, hundreds of dry hairs side by side in ragged clumps that
-- fade in from nothing and out again. GRAIN is how much of him one pixel covers, so a hair is always about as fine as the film's.
local GRAIN = 9
local function brush(x0, y0, x1, y1, x2, y2, w, c, a)      -- one hair: clear at its root, its edges and its tip
    if N + 12 > CAP then return end
    local dx, dy = x2 - x0, y2 - y0
    local d = max(.01, sqrt(dx * dx + dy * dy))
    local nx, ny, r, g, b = -dy / d * w, dx / d * w, c[1], c[2], c[3]
    corner(x0, y0, 0, r, g, b, 0) corner(x1 - nx, y1 - ny, 0, r, g, b, 0) corner(x1, y1, 0, r, g, b, a) corner(x0, y0, 0, r, g, b, 0) corner(x1, y1, 0, r, g, b, a) corner(x1 + nx, y1 + ny, 0, r, g, b, 0)
    corner(x1 - nx, y1 - ny, 0, r, g, b, 0) corner(x2, y2, 0, r, g, b, 0) corner(x1, y1, 0, r, g, b, a) corner(x1, y1, 0, r, g, b, a) corner(x2, y2, 0, r, g, b, 0) corner(x1 + nx, y1 + ny, 0, r, g, b, 0)
end
local OLIVE, LIME = { 150, 172, 34 }, { 206, 230, 52 }
-- A clump: across (tx, ty) it is `wide`, along (vx, vy) it stands `tall`, highest somewhere near its middle.
local function tuft(x, y, tx, ty, vx, vy, wide, tall, seed, d, k, most)
    local w = max(.55, min(5, 1.5 * GRAIN))
    local n = min(most, floor(wide / (w * .92)))
    if n < 3 or k <= .02 then return end
    w = max(w, wide / n * .98)
    local top = (hash(seed, 1) - .5) * .7
    for i = 1, 5 do                                          -- the wash under the hairs
        local s = (i - 3) / 2.6
        local l = tall * (1 - abs(s) ^ 1.6 * .8) * .9
        local bx, by = x + tx * s * wide * .5, y + ty * s * wide * .5
        brush(bx - vx * tall * .25, by - vy * tall * .25, bx + vx * l * .38, by + vy * l * .38, bx + vx * l, by + vy * l, wide * .24, RIM, 78 * k)
    end
    local step = d // 3
    for i = 1, n do
        local s = (i - .5 + (hash(i, seed) - .5) * .8) / n * 2 - 1
        local off = s - top
        local env = 1 - min(1, abs(off) / (off < 0 and 1 + top or 1 - top)) ^ 1.7
        local rag = hash(i, seed + step)
        local l = tall * (.16 + .84 * env) * (.66 + .34 * rag)
        local lean = s * .16 + (hash(i, seed + 7) - .5) * .05
        local ux, uy = vx + tx * lean, vy + ty * lean
        local from = -tall * (.10 + .22 * hash(i, seed + 3))
        local bx, by = x + tx * s * wide * .5, y + ty * s * wide * .5
        local bend = tall * .03 * sin(d * .35 + s * 3 + seed)
        local tone = hash(i, seed + 11)
        brush(bx + ux * from, by + uy * from, bx + ux * l * .66 + tx * bend, by + uy * l * .66 + ty * bend, bx + ux * l + tx * bend * 2, by + uy * l + ty * bend * 2, w * (.55 + .5 * rag), tone < .28 and OLIVE or tone > .82 and TIP or LIME, (105 + 130 * hash(i, seed + 5)) * k * (.45 + .55 * env))
    end
end
-- Whether any of a clump is in the picture: a sheet has only so many hairs, and none are spent out of sight.
local function on_screen(e, x, y, r)
    local a, l = e.anchor, gLakituState
    if not a then return true end
    local px, py, pz = a.x + e.dz * x - l.pos.x, a.y + y - l.pos.y, a.z - e.dx * x - l.pos.z
    local fx, fy, fz = l.focus.x - l.pos.x, l.focus.y - l.pos.y, l.focus.z - l.pos.z
    local f = max(1, sqrt(fx * fx + fy * fy + fz * fz))
    fx, fy, fz = fx / f, fy / f, fz / f
    local z = px * fx + py * fy + pz * fz
    if z < -r then return false end
    local q = sqrt(max(0, px * px + py * py + pz * pz - z * z))
    return q - r < max(1, z) * a.wide
end
-- part 0 is behind him and on his own sheet, parts 1 to e.parts on sheets of their own, and `front` passes before him.
local function tufts(e, t, d, part, front)
    local k, parts = e.power, e.parts or 0
    local list, total = {}, 0
    for side = -1, 1, 2 do
        local X, Y, D, far = trace(e, side)
        local count = front and 5 or 13
        for i = 1, count do
            local id = i + (side > 0 and 60 or 0) + e.seed + (front and 300 or 0)
            local age = t * (.012 + .008 * hash(id, 1)) + hash(id, 2)
            local cycle = floor(age)
            local a, seed = age - cycle, id * 13 + cycle * 37
            local at = clamp((i - .5 + .7 * (hash(seed, 3) - .5)) / count * .97 + a * .07)
            local x, y, tx, ty = along(X, Y, D, far, at)
            local nx, ny = ty * side, -tx * side
            local face = min(0, nx * e.fx + ny * e.fy)
            local pull = (.62 + e.drag) * (1 + face)
            local vx, vy = nx * (front and .25 or 1) + e.fx * pull, ny * (front and .25 or 1) + e.fy * pull
            local v = 1 / max(.01, sqrt(vx * vx + vy * vy))
            vx, vy = vx * v, vy * v
            local tall = (1 + face * e.drag * .7) * (.35 + .65 * e.reach) * (92 + 104 * hash(seed, 5))
            local wide = (92 + 96 * hash(seed, 6)) * (.7 + .3 * e.reach)
            local inside = front and 40 + 150 * hash(seed, 9) or 12
            x, y = x - nx * inside + vx * a * 46, y - ny * inside + vy * a * 46
            if on_screen(e, x + vx * tall * .4, y + vy * tall * .4, tall * .7) then list[#list + 1] = { x, y, vy, -vx, vx, vy, wide, tall, seed, sin(pi * a) ^ .55 * k * (front and .62 or 1) } end
        end
    end
    local share = floor((CAP - N) / 12 * (front and 1 or parts + 1) / max(1, #list)) - 6
    for i, q in ipairs(list) do if front or (i - 1) % (parts + 1) == part then tuft(q[1], q[2], q[3], q[4], q[5], q[6], q[7], q[8], q[9], d, q[10], share) end end
end
-- The rest of the time (38:46): a glow at his back that shows all round his real outline, and clumps of blades standing out from it.
local CLUMPS = 11
local function spikes(e, t, u, d)
    local k = e.power
    wrap(e, 8, 1.6, 44, .62, 250)
    for side = -1, 1, 2 do
        local edge = side > 0 and e.R or e.L
        for j = 1, ROWS do
            local s, mid = e.low + (j - 1) * e.step, e.C[j]
            local w = edge[j] - mid
            local puff = 1 - abs((j - 1) / (ROWS - 1) * 2 - 1) ^ 3
            column(1, place(e, s, mid)) column(2, place(e, s, mid + w * .7)) column(3, place(e, s, edge[j])) column(4, place(e, s, edge[j] + side * (30 + 62 * puff) * min(1, .25 + e.reach)))
            column(5, place(e, s, edge[j] + side * (60 + 190 * puff) * min(1, .25 + e.reach)))
            footing_row(e, j)
            if j > 1 then
                strip(1, VEIL, 70 * k, 2, RIM, 120 * k)
                strip(2, RIM, 120 * k, 3, RIM, 128 * k)
                if GRAIN < .92 then strip(3, RIM, 116 * k, 4, RIM, 62 * k) strip(4, RIM, 62 * k, 5, RIM, 0) else strip(3, RIM, 128 * k, 4, RIM, 0) end
            end
            WAS, NOW = NOW, WAS
        end
        local X, Y, D, far = trace(e, side)
        for i = 1, GRAIN < .92 and 0 or CLUMPS do
            local id = i + (side > 0 and 40 or 0) + e.seed
            local at = (i - .5 + .5 * (hash(id, 3) - .5) + .18 * sin(d * .5 + i * 2)) / CLUMPS * .97
            local x, y, tx, ty = along(X, Y, D, far, at)
            local nx, ny = ty * side, -tx * side
            local face = min(0, nx * e.fx + ny * e.fy)           -- facing where he is going, it is pressed close to him
            local pull = (.5 + e.drag) * (1 + face)
            local reach = (1 + face * e.drag * .7) * e.reach * (120 + 95 * hash(id, 1)) * (.8 + .34 * hash(id, d // 2)) * (i % 2 == 0 and 1 or .72)
            for j = -2, 2 do
                local spread = j * .17 + .08 * (hash(i * 9 + j, d) - .5)
                local vx, vy = nx + tx * spread + e.fx * pull, ny + ty * spread + e.fy * pull
                local v = 1 / max(.01, sqrt(vx * vx + vy * vy))
                vx, vy = vx * v, vy * v
                local bx, by = x + tx * j * 15 - nx * 14, y + ty * j * 15 - ny * 14
                local l = reach * (1 - abs(j) * .2) * (.86 + .28 * hash(i * 7 + j, d + 5)) * (1 + e.drag * .5)
                lick(bx - vx * 26, by - vy * 26, bx + vx * l * .32, by + vy * l * .32, bx + vx * l * .66 - vy * j * 4, by + vy * l * .66 + vx * j * 4, bx + vx * l, by + vy * l,
                    16 - abs(j) * 3, RIM, (134 + 26 * (2 - abs(j))) * k, j % 2 == 0 and TIP or RIM)
            end
        end
    end
    if GRAIN < .92 then tufts(e, t, d, 0) end
end
local function aura_part(e, t, u, d)
    local a = e.whole
    if a.gone or not a.blades or a.grain >= (e.front and .62 or .92) or a.low == nil then return end
    GRAIN = a.grain
    tufts(a, t, t // 2, e.part, e.front)
end
local function aura(e, t, u, d)
    if not silhouette(e.m, e.dx, e.dz) then return end
    GRAIN = e.grain or 9
    LOW = e.blades and e.floor and 210 or 0
    d = t // 2                                                -- wrapped to him every frame, its flicker still on twos
    if e.blades then spikes(e, t, u, d) else flame(e, t, u, d) end
    LOW = 0
end

------------------------------------------------------------------------------------------------------------------------
-- Light: the ball, its gold rings, the dome, stars and rays
------------------------------------------------------------------------------------------------------------------------

-- A broken fleck, seven-sided and never the same twice.
local function chip(x, y, r, turn, seed, c, a)
    local px, py, fx, fy
    for i = 0, 6 do
        local m = turn + i / 7 * TAU
        local l = r * (.6 + .55 * hash(seed, i))
        local qx, qy = cos(m) * l, sin(m) * l * .62
        local bx, by = x + qx * cos(turn) - qy * sin(turn), y + qx * sin(turn) + qy * cos(turn)
        if px then tri(x, y, a, px, py, a, bx, by, a, c) else fx, fy = bx, by end
        px, py = bx, by
    end
    tri(x, y, a, px, py, a, fx, fy, a, c)
end
-- A round body of light with no hard step anywhere in it: rows of { reach, color, strength }, and an edge that swells and shrinks.
local function glow(x, y, r, rows, n, wob)
    local px, py, pw
    for i = 0, n do
        local a = i / n * TAU
        local qx, qy, qw = cos(a), sin(a), wob and wob(a) or 1
        if px then
            local c0 = rows[1]
            if N + 3 <= CAP then
                corner(x, y, 0, c0[2][1], c0[2][2], c0[2][3], c0[3])
                local c1 = rows[2]
                corner(x + px * r * c1[1] * pw, y + py * r * c1[1] * pw, 0, c1[2][1], c1[2][2], c1[2][3], c1[3]) corner(x + qx * r * c1[1] * qw, y + qy * r * c1[1] * qw, 0, c1[2][1], c1[2][2], c1[2][3], c1[3])
            end
            for k = 3, #rows do
                local p, q = rows[k - 1], rows[k]
                local p1, p2, q1, q2 = r * p[1] * pw, r * p[1] * qw, r * q[1] * pw, r * q[1] * qw
                band(x + px * p1, y + py * p1, x + qx * p2, y + qy * p2, p[2], p[3], x + px * q1, y + py * q1, x + qx * q2, y + qy * q2, q[2], q[3])
            end
        end
        px, py, pw = qx, qy, qw
    end
end
local BLAZE, JADE, EMERALD, MOSS = { 150, 255, 226 }, { 26, 246, 176 }, { 12, 206, 96 }, { 24, 150, 40 }
-- A continuous, luminous surface. Thin crescents follow the curvature and
-- change length under the moving light rather than orbiting flat polygon chips.
local function ball_shape(x,y,r,d,seed,strength)
    local s=strength or 1
    local count = CAP < 2000 and 28 or (r > 185 and 64 or 36)
    glow(x,y,r,{
        {0, WHITE,255*s},{.53,WHITE,255*s},{.77,{207,255,233},255*s},
        {.91,{119,255,199},255*s},{.978,{39,245,155},255*s},{.996,{203,255,240},255*s},
        {1.01,{79,255,191},219*s},{1.12,{7,244,143},146*s},
        {1.35,{2,225,123},61*s},{1.69,{10,186,116},23*s},{2.14,EMERALD,0}
    },count)
    if r < 185 or CAP < 2000 then return end
    for i=1,8 do
        local a=hash(i,seed+11)*TAU+d*(.003+.013*hash(i,seed+17))
        local span=.18+.62*hash(i,seed+3)
        local k=.86+.06*sin(i*3.813+d*.083)
        local lx,ly,rx,ry
        for j=0,12 do
            local u=j/12
            local q=a+u*span
            local f=k+u*.055
            local h=f+sin(u*pi)^.75*(.009+.021*hash(i,seed+49))
            local ax,ay=x+r*cos(q)*f,y+r*sin(q)*f
            local bx,by=x+r*cos(q)*h,y+r*sin(q)*h
            if lx then band(lx,ly,rx,ry,WHITE,122*s,ax,ay,bx,by,WHITE,122*s) end
            lx,ly,rx,ry=ax,ay,bx,by
        end
    end
end

local function rays(x, y, r, reach, n, d, seed, c, a)
    for i = 1, n do
        local t = hash(i + seed, d // 3) * TAU
        local w = .018 + .05 * hash(i + seed, d // 3 + 9)
        local l = reach * (.55 + .45 * hash(i, d))
        band(x + cos(t - w) * r, y + sin(t - w) * r, x + cos(t + w) * r, y + sin(t + w) * r, c, a, x + cos(t - w) * l, y + sin(t - w) * l, x + cos(t + w) * l, y + sin(t + w) * l, c, 0)
    end
end
local function ball(e, t, u, d)
    d = t
    e.twos, e.drawn_r = e.charge and 1 or 4, e.r
    if e.charge then rays(0, 0, e.r * .9, e.r * 1.6 + 260 * e.charge, 6, d, e.seed, { 92, 255, 150 }, 120) end
    ball_shape(0, 0, e.r, d, e.seed)
end
-- A thin line of light running out through the air, one behind another (48:34).
local function rings(e, t, u, d)
    for i = 0, (e.count or 2) - 1 do
        local v = clamp((t - i * 4) / (e.life - i * 4))
        if t >= i * 4 then
            local r = mix(e.from, e.to, out_ease(v))
            local a = 178 * (1 - v) ^ .8
            ring(0, 0, r * .94, GOLD, 0, r, GOLD, a * .6, 60, e.squash)
            ring(0, 0, r, GOLD, a * .6, r * 1.02, GOLD, 0, 60, e.squash)
        end
    end
end
local BEHIND = 190                                           -- how far back the ball stands
------------------------------------------------------------------------------------------------------------------------
-- The sphere of ki he gathers round himself (48:18 and 48:27): a perfect, steady circle, blazing white-green with a deep green rim.
-- In the film it is simply laid over the picture, ground and all, with him in front. A flat sheet cannot do that here, as the
-- ground would cut it. So each corner is slid along the viewer's own line of sight, which moves nothing on the screen: back to
-- just behind him, or, where the ground comes first, onto the ground. From the lens it is one unbroken circle.
------------------------------------------------------------------------------------------------------------------------

local NIGHT = { 4, 34, 40 }
local function laid(e, rows, n, depth, k)
    local l, f = gLakituState.pos, e.of
    local ex, ey, ez = l.x - e.x, l.y - e.y, l.z - e.z         -- the lens, from the middle of the circle
    local far = max(1, sqrt(ex * ex + ey * ey + ez * ez))
    local flat = max(1, sqrt(ex * ex + ez * ez))
    local rx, rz = ez / flat, -ex / flat                      -- across the picture, and up it
    local ux, uy, uz = -ex / flat * ey / far, flat / far, -ez / flat * ey / far
    local back, clear = max(.1, (far + depth) / far), 1 - 130 / far
    local nx, ny, nz = f.nx, f.ny, f.nz
    local high = nx * ex + ny * (l.y - f.ground) + nz * ez     -- how far the lens is over the ground he stands on
    local function spot(c, s, q, outside)
        local x, y, z = (rx * c + ux * s) * q - ex, uy * s * q - ey, (rz * c + uz * s) * q - ez
        -- He never reaches the rim, so from there out it all hangs well in front of the scenery.
        local down, t = nx * x + ny * y + nz * z, outside and .6 or back
        if down < 0 and high > 5 then
            local g = (high - 5) / -down
            -- Lower on the screen than his feet nothing of his is in the way, so it comes well clear of any ledge or bump there.
            if outside then g = g * .85 elseif g < clear then g = min(g, max(.5, g - (clear - g) * 2)) end
            t = min(t, g)
        end
        return ex + x * t, ey + y * t, ez + z * t
    end
    local r = e.r
    local X, Y, Z = {}, {}, {}
    for j = 1, #rows do X[j], Y[j], Z[j] = spot(1, 0, r * rows[j][1], rows[j][1] > .95) end
    local P, at = P, N
    local fresh = e.rows ~= rows or e.k ~= k or e.at ~= at
    e.rows, e.k, e.at = rows, k, at
    local function put(x, y, z, c, a)
        at = at + 1
        local v = P[at]
        v.x, v.y, v.z = x, y, z
        if fresh then v.r, v.g, v.b, v.a = c[1], c[2], c[3], a < 0 and 0 or a > 255 and 255 or a end
    end
    for i = 1, n do
        local a = i / n * TAU
        local s, c = sin(a), cos(a)
        local ax, ay, az, bx, by, bz, p
        for j = 1, #rows do
            local w = rows[j]
            local x1, y1, z1 = X[j], Y[j], Z[j]
            local x2, y2, z2 = spot(c, s, r * w[1], w[1] > .95)
            if p and at + 6 <= CAP then
                local g, h, u, v = p[2], w[2], p[3] * k, w[3] * k
                put(ax, ay, az, g, u) put(x1, y1, z1, h, v) put(x2, y2, z2, h, v)
                if p[1] > 0 then put(ax, ay, az, g, u) put(x2, y2, z2, h, v) put(bx, by, bz, g, u) end
            end
            X[j], Y[j], Z[j] = x2, y2, z2
            ax, ay, az, bx, by, bz, p = x1, y1, z1, x2, y2, z2, w
        end
    end
    N = at
end
-- One run of color from his middle out to where the day is only a little dimmed. The rim is the one hard edge.
local ORB = {
    { 0, { 232, 255, 248 }, 246 }, { .32, { 224, 255, 246 }, 246 }, { .48, { 208, 255, 241 }, 246 }, { .6, { 178, 255, 232 }, 246 }, { .7, { 132, 255, 218 }, 246 },
    { .78, { 78, 252, 196 }, 246 }, { .85, { 36, 240, 162 }, 246 }, { .91, { 18, 224, 126 }, 246 }, { .96, { 14, 200, 94 }, 244 }, { 1, { 18, 172, 66 }, 236 },
    { 1.012, { 54, 240, 150 }, 186 }, { 1.1, { 30, 214, 122 }, 132 }, { 1.36, { 10, 112, 80 }, 100 }, { 2.1, NIGHT, 112 }, { 3.2, NIGHT, 62 }, { 4.6, NIGHT, 0 } }
local function orb(e, t) laid(e, ORB, 48, BEHIND, e.fade or 1) end
-- Gold rings running out from it (36:45): hard outside, melting inward.
local function orb_rings(e, t)
    for i = 0, 1 do
        local v = (t / 34 + i / 2) % 1
        local q, a = 1.06 + 1.7 * v, 170 * min(1, v * 6) * (1 - v)
        laid(e, { { q * .84, GOLD, 0 }, { q, GOLD, a }, { q * 1.01, GOLD, 0 } }, 60, BEHIND, e.fade or 1)
    end
end
-- And the same light over his own drawing.
local SHEEN = { { 0, JADE, 58 }, { .3, JADE, 58 }, { .55, JADE, 60 }, { .75, JADE, 52 }, { .95, JADE, 0 } }
local function sheen(e, t) laid(e, SHEEN, 48, -190, e.fade or 1) end
-- He is standing in it: a soft shadow on the ground at his feet.
local function footing(e)
    local f, at = e.of, N
    ring(0, 0, 0, { 6, 116, 84 }, 150 * (e.fade or 1), 90, { 6, 130, 92 }, 120 * (e.fade or 1), 28, .62)
    ring(0, 0, 90, { 6, 130, 92 }, 120 * (e.fade or 1), 210, { 10, 170, 120 }, 0, 28, .62)
    for i = at + 1, N do
        local v = P[i]
        local x, z = v.x, -v.y
        v.x, v.y, v.z = x, f.ground - e.y + 9 - (f.nx * x + f.nz * z) / f.ny, z
    end
end

------------------------------------------------------------------------------------------------------------------------
-- Painted shapes: no circles and no triangles, but outlines worked out by hand-like rules, laid over each other like cels
------------------------------------------------------------------------------------------------------------------------

-- One shape: a middle, and an edge given as reach at even steps round it. out is how much of the paint is left at the edge.
local function paint(x, y, w, h, turn, edge, c, a, out, rim)
    local n = #edge
    local X, Y = edge.X, edge.Y
    if not X then                                      -- the edge itself is worked out once, and only turned after that
        X, Y = {}, {}
        for k = 0, n do local t, l = k * TAU / n, edge[k % n + 1] X[k + 1], Y[k + 1] = cos(t) * l, sin(t) * l end
        edge.X, edge.Y = X, Y
    end
    local ct, st, P = cos(turn), sin(turn), P
    for g = 0, n // 30 - 1 do
        local at = N
        if at + 32 > CAP then return end
        N = at + 32
        local e, q = out or a, rim or c
        local key = c[1] * 65536 + c[2] * 256 + c[3] + a * 16777216 + e * 4294967296 + q[1] * .5 + q[2] * .001
        local fresh = TONE[at] ~= key
        TONE[at] = key
        local v = P[at + 1]
        v.x, v.y, v.z = x, y, 0
        if fresh then
            v.r, v.g, v.b, v.a = c[1], c[2], c[3], a
            local r, g, b = q[1], q[2], q[3]
            for i = at + 2, at + 32 do v = P[i] v.z, v.r, v.g, v.b, v.a = 0, r, g, b, e end
        end
        local cw, sw, ch, sh = ct * w, st * w, ct * h, st * h
        local from, to = g * 30, at + 1
        for i = 1, 31 do
            local p, s = X[from + i], Y[from + i]
            v = P[to + i]
            v.x, v.y = x + cw * p - sw * s, y + sh * p + ch * s
        end
    end
end
local function whole(k) return floor(255 * clamp(k)) end

-- The edge of a billow: swellings of uneven width meeting in shallow creases. hooks turns some of them into torn curls.
local EDGES = {}
local function swell(seed, n, bumps, deep, hooks)
    local cuts, sum = {}, 0
    for i = 1, bumps do cuts[i] = .55 + .9 * hash(seed, i) sum = sum + cuts[i] end
    local out, i, from, wide = {}, 1, 0, cuts[1] / sum
    for k = 0, n * 30 - 1 do
        local u = k / (n * 30)
        while u >= from + wide and i < bumps do from, i = from + wide, i + 1 wide = cuts[i] / sum end
        local v = (u - from) / wide
        local big = deep * (.5 + .9 * hash(seed, i + 20)) * min(1.5, wide * bumps)
        if hooks and hash(seed, i + 40) < hooks then        -- swells slowly, curls over and cuts straight back
            out[k + 1] = 1 - deep * .9 + big * 2.1 * v ^ 1.7
        else
            out[k + 1] = 1 - deep * .5 + big * max(0, sin(v * pi)) ^ .62
        end
        out[k + 1] = out[k + 1] * (1 + .045 * sin(u * TAU * 2 + seed) + .03 * sin(u * TAU * 3 + seed * 2))
    end
    return out
end
for i = 1, 7 do EDGES[i] = { swell(i, 2, 6 + i % 3, .1), swell(i + 50, 2, 6 + i % 2, .13, .4), swell(i + 90, 1, 3 + i % 2, .16, .5) } end
-- A soft round for airbrushed light.
local SOFT = {}
for i = 1, 30 do SOFT[i] = 1 end

-- A burst of jagged fire from one spot: a few tongues side by side, one of them long, all torn along their edges.
local function spray(x, y, dir, long, wide, seed, c, a, thin, tail)
    local at = N
    if at + 32 > CAP then return end
    N = at + 32
    local key = c[1] * 65536 + c[2] * 256 + c[3] + a * 16777216
    local fresh = TONE[at] ~= key or tail
    TONE[at] = key
    local n = 3 + seed % 3
    local each = 30 // n                                   -- corners for one tongue: up one side by steps, down the other
    local v = P[at + 1]
    local ux, uy = cos(dir), sin(dir)
    local foot = long * wide
    v.x, v.y, v.z = x - ux * long * .1, y - uy * long * .1, 0
    if fresh then v.r, v.g, v.b, v.a = c[1], c[2], c[3], a end
    local was, g, mid, tall, tip = -1, 0, 0, 0, 0
    for k = 0, 30 do
        local i = min(n - 1, k // each)
        local j = min(1, (k - i * each) / each)
        if i ~= was then
            was, g, mid = i, hash(seed, i + 11), (i + .5) / n * 2 - 1
            tall = (i == seed % n and 1 or .3 + .45 * hash(seed, i + 1)) * (1 - .25 * abs(mid))
            tip = .3 + .4 * g                              -- where along its foot the point stands
        end
        local side, up = (i + j) / n * 2 - 1, 0
        if j < tip then up = (j / tip) ^ 1.7 else up = ((1 - j) / (1 - tip)) ^ 1.35 end
        if k % 2 == 1 and up < .8 and up > .08 then up = up * (.62 + .2 * hash(seed, k)) end     -- torn
        local lean = mid * .55 + (g - .5) * .5
        local out, off = tall * up * long, side * foot * (1 - .5 * up * (thin or 1)) + lean * tall * up * long * .55
        v = P[at + k + 2]
        v.x, v.y, v.z = x + ux * out - uy * off, y + uy * out + ux * off, 0
        if fresh then v.r, v.g, v.b, v.a = c[1], c[2], c[3], tail and floor(mix(a, tail, min(1, tall * up * 1.3))) or a end
    end
end

-- The star of a hit (47:44): ragged needles of every length with a green-white bloom behind them. Airbrushed: each
-- needle thins away to nothing.
local function needles(s, d, seed, c, a, grow, tail)
    local n = 19
    local px, py
    for i = 0, n * 2 do
        local tip = i % 2 == 1
        local m = (i + (tip and 1.5 * (hash(i + seed, d) - .5) or 0)) / (n * 2) * TAU
        local h = hash(i + seed, d + 3)
        local l = s * (tip and .32 + .5 * h ^ 1.6 or .17 + .1 * h) + grow
        if i == n * 2 then m, l = TAU, s * (.17 + .1 * hash(seed, d + 3)) + grow elseif i == 0 then l = s * (.17 + .1 * hash(seed, d + 3)) + grow end
        local x, y = cos(m) * l, sin(m) * l
        if px then tri(0, 0, a, px, py, tip and a or tail, x, y, tip and tail or a, c) end
        px, py = x, y
    end
end
local function star(e, t, u, d)
    local s = e.size * mix(.8, 1.15, out_ease(u * 2))
    local k = u < .5 and 1 or (1 - u) / .5
    ring(0, 0, 0, e.tint, 170 * k, s * 1.05, e.tint, 0, 44)
    needles(s * 1.08, d, e.seed, e.tint, 190 * k, s * .04, 0)
    needles(s, d, e.seed, WHITE, 255 * k, 0, 60 * k)
    ring(0, 0, 0, WHITE, 255 * k, s * .3, WHITE, 0, 30)
end

------------------------------------------------------------------------------------------------------------------------
-- Fire and smoke, as Toei paints them (47:45, 38:38, 47:06). Lobes go down from the outside in, each over the last: a deep
-- tone with a swelling edge, a light patch turned to the light with an edge that curls over, and a curl inside the patch.
------------------------------------------------------------------------------------------------------------------------

local GOLDEN = { { 192, 153, 66 }, { 216, 204, 138 }, { 204, 179, 102 } }
local PURPLE = { { 68, 46, 72 }, { 114, 88, 124 }, { 92, 68, 100 } }
local ASHEN = { { 82, 80, 94 }, { 140, 134, 154 }, { 110, 106, 124 } }
local POWDER = { { 150, 140, 170 }, { 226, 224, 234 }, { 192, 186, 208 } }
local LICK, HEAT = { 200, 160, 82 }, { 140, 54, 118 }
local function between(p, q, k)
    if k <= 0 then return p elseif k >= 1 then return q end
    k = floor(k * 4 + .5) / 4
    return { floor(mix(p[1], q[1], k)), floor(mix(p[2], q[2], k)), floor(mix(p[3], q[3], k)) }
end
local function lobe(x, y, r, b, tones, was, k, lx, ly, torn, turn)
    local set = EDGES[b.shape]
    local deep, light, line = between(was[1], tones[1], k), between(was[2], tones[2], k), between(was[3], tones[3], k)
    local a = whole((1 - torn) * 8)
    local edge = set[1]
    local w, h = r, r * b.flat * (1 - torn * .2)
    if torn == 0 then paint(x, y, w + 2.6, h + 2.6, b.turn + turn, edge, line, 255) end
    paint(x, y, w, h, b.turn + turn, edge, deep, a)
    local px, py = x + lx * r * b.slip, y + ly * h * b.slip
    paint(px, py, w * (.94 - b.slip), h * (.92 - b.slip), b.turn * 2 + turn * 1.6, set[2], light, a)
    if torn > .3 or b.r < .2 then return end
    -- The curl: a stroke of the deep tone, left where a second light shape lies over it.
    local m, q = b.curl + turn * 2.4, .24 * r
    local cx, cy, big = px + cos(m) * q, py + sin(m) * q * b.flat, .26 + .14 * b.h
    paint(cx, cy, r * big, h * big * .92, m, set[3], deep, a)
    paint(cx - cos(m + .5) * r * .1, cy - sin(m + .5) * h * .1, r * (big + .01), h * big * .93, m + .2, set[3], light, a)
end

-- Where everything goes, settled once: rings of lobes, and fire that shows between one ring and the next.
local function plan(e)
    local list, s = {}, e.seed
    local function ring_of(n, q, r, from)
        for i = 1, n do
            local h, g = hash(i + from, s), hash(i + from, s + 31)
            local a = (i + .7 * (h - .5)) / n * TAU + from + s
            list[#list + 1] = { a = a, q = q * (.84 + .3 * g), r = r * (.76 + .5 * hash(i + from, s + 13)), slip = .16 + .12 * hash(i, s + from), shape = 1 + (i * 3 + from + s) % 7, turn = h * TAU, curl = g * TAU, flat = .88 + .16 * g, h = h, order = from }
        end
    end
    local function fire_of(n, q, long, from)
        for i = 1, n do
            local h, g = hash(i + from, s + 7), hash(i + from, s + 47)
            list[#list + 1] = { fire = true, a = (i + .8 * (h - .5)) / n * TAU + from * 1.7 + s, q = q, long = long * (.65 + .7 * g), seed = floor(h * 9000) + i, wide = .32 + .16 * g }
        end
    end
    if e.fire then
        fire_of(8, .78, .6, 1) ring_of(1, .05, .66, 7) ring_of(10, .74, .31, 2) fire_of(4, .54, .5, 3) ring_of(5, .42, .36, 4) fire_of(3, .3, .46, 5) ring_of(2, .15, .37, 6)
    else
        ring_of(5, .62, .4, 2) ring_of(3, .22, .46, 4)
    end
    return list
end
local function cloud(e, t, u, d)
    if u > .35 then e.twos = 3 end                        -- once it only drifts, a new drawing every third frame will do
    e.list = e.list or plan(e)
    local R = e.size * (.34 + .66 * out_ease(u * 2.4)) * (1 + .1 * u)
    local up = e.lift * R * u
    if e.skirt then                                           -- dust drags out along the ground in torn streaks (47:06)
        local k = 1 - clamp((u - .45) / .4)
        if k > 0 then
            for side = -1, 1, 2 do for i = 1, 3 do
                local h = hash(i + side * 5, e.seed)
                spray(side * R * .3, -R * (.17 - .09 * i), side > 0 and .04 * i or pi - .04 * i, R * e.wide * (.8 + .5 * h), .09 * k, e.seed + i * 7 + side, i == 2 and POWDER[2] or POWDER[1], 255, .4)
            end end
        end
    end
    for i, b in ipairs(e.list) do
        local dx, dy = cos(b.a), sin(b.a)
        if b.fire then
            local heat = clamp((.5 - u) * 7) * min(1, .55 + u * 6)
            if heat > .05 then
                local x, y = dx * b.q * R * e.wide, dy * b.q * R * e.high + up
                local long = b.long * R * heat * (.94 + .12 * hash(i, d))
                if not e.ground or y > R * .3 - e.ground then
                paint(x + dx * long * .3, y + dy * long * .3, long * .95, long * .95, 0, SOFT, HEAT, whole((b.q > .7 and .5 or .13) * heat), 0)
                spray(x, y, b.a + .12 * sin(i * 2 + d * .5), long, b.wide, b.seed + d // 3, HEAT, 255)
                end
            end
        else
            local cool = e.fire and u * 1.42 + .13 * (b.q - .5) + .1 * (b.h - .5) or 1
            local torn = clamp((u - .56 - .24 * b.h) / .2)      -- each comes apart in its own time
            if torn < 1 then
                local out = b.q * R * (1 + .3 * torn)
                local x, y = dx * out * e.wide, dy * out * e.high + up + R * .1 * b.h * u
                local r = b.r * R * (e.fat or 1) * (1 - torn ^ 1.6 * .92)
                if e.ground then y = max(y, r * .5 - e.ground) end
                local tones, was, k = e.tones, e.tones, 1
                -- In the fire the light is at the heart. Smoke is lit from above.
                local lx, ly = -dx * min(1, b.q * 2.2), -dy * min(1, b.q * 2.2)
                if e.fire then
                    if cool < .8 then tones, was, k = PURPLE, GOLDEN, clamp((cool - .5) * 14) else tones, was, k = ASHEN, PURPLE, clamp((cool - .8) * 7) end
                    local v = clamp((cool - .5) * 5)
                    lx, ly = mix(lx, -.45, v), mix(ly, .8, v)
                else lx, ly = -.35, .85 end
                lobe(x, y, r, b, tones, was, k, lx, ly, torn, t * .012 * (b.h - .5) + .05 * hash(i, d // 2))
                if e.fire and cool > .52 and cool < .95 and torn == 0 then      -- fire still licking out of the creases (38:38)
                    local z, small = d // 3, 1 - (cool - .52) / .43
                    for j = 1, 2 do
                        local a = b.curl + j * 2.3 + .5 * hash(i + z, j)
                        spray(x + cos(a) * r * .62, y + sin(a) * r * .6, a + 1.25 * (j * 2 - 3), r * (.36 + .4 * hash(i, j + z)) * small ^ .5, .5, i * 5 + j + z, LICK, 255)
                    end
                end
            end
        end
    end
end

-- Thin arcs of fire thrown clear of the cloud, each with a stone at its head, and the grit blown out across it.
local function streamers(e, t, u, d)
    local k, R = whole((1 - u) * 5), e.size
    for i = 1, 5 do
        local h, g = hash(i, e.seed), hash(i, e.seed + 5)
        local a = pi * (-.12 + 1.24 * (i - .5 + .5 * (h - .5)) / 5)
        local far, head, tail = R * (1.25 + .55 * g), out_ease(u * 1.7), clamp(u * 1.5 - .25)
        local px, py, pw
        for j = 0, 9 do
            local v = mix(tail, head, j / 9)
            local q = R * .4 + far * v
            local x, y = cos(a) * q, sin(a) * q * .9 - R * 1.05 * v * v * v
            local w = R * .036 * (1 - j / 9) ^ .7 * (.8 + .4 * hash(i, j + d))
            if px then
                local dx, dy = x - px, y - py
                local l = max(1, sqrt(dx * dx + dy * dy))
                local nx, ny = -dy / l, dx / l
                band(px + nx * pw, py + ny * pw, px, py, GOLDEN[2], k, x + nx * w, y + ny * w, x, y, GOLDEN[2], k)
                band(px, py, px - nx * pw * .7, py - ny * pw * .7, GOLDEN[1], k, x, y, x - nx * w * .7, y - ny * w * .7, GOLDEN[1], k)
            end
            px, py, pw = x, y, w
        end
    end
end
local function grit(e, t, u, d)
    local a = whole((1 - u) * 4)
    for i = 1, 38 do
        local h, g = hash(i, e.seed + 1), hash(i, e.seed + 2)
        local l = e.size * (.12 + 1.2 * g) * (.35 + .75 * out_ease(u * 1.6))
        local m = h * TAU
        local r = e.size * (i % 9 == 0 and .042 or .008 + .009 * hash(i, 3))
        local x, y = cos(m) * l, sin(m) * l - e.size * .35 * u * u * g
        chip(x, y, r, h * 9 + t * .1, i, INK, a)
        if i % 9 == 0 then chip(x, y, r * .62, h * 9 + t * .1, i, i % 2 == 0 and GOLDEN[1] or PURPLE[2], a) end
    end
end

-- His own light first (48:35): a ragged tear of green-white with a hard bright edge, a green bloom round it and gold fire at its rim.
local function tear(seed)
    local e = {}
    local n, i, tip, from, wide = 240, 0, 1, 0, 0
    for k = 0, n - 1 do
        if k >= from + wide then from, i = k, i + 1 wide, tip = 6 + floor(17 * hash(seed, i) ^ 1.6), .74 + .4 * hash(seed, i + 30) ^ 2 end
        local v = (k - from) / wide
        local peak = .35 + .3 * hash(seed, i + 60)
        e[k + 1] = mix(.66, tip, v < peak and (v / peak) ^ 1.6 or ((1 - v) / (1 - peak)) ^ 1.3) - (k % 3 == 1 and .03 + .09 * hash(seed, k) or 0)
        if k % 30 == 0 then e[k + 1] = .56 end               -- each fan of 30 is closed by a straight side between its two ends, so both ends stay in
    end
    return e
end
local function blast(e, t, u, d)
    local r = e.size * mix(.35, 1.15, out_ease(u * 1.7))
    local k = u < .5 and 1 or (1 - u) / .5
    if not e.tear or d ~= e.drawn then e.tear, e.drawn = tear(e.seed + d % 3), d end
    paint(0, 0, r * 1.7, r * 1.7, 0, SOFT, GREEN, whole(.8 * k), 0)
    for i = 1, 11 do                                          -- tongues of gold fire, solid like the rest of the drawing
        local a = (i + .8 * hash(i, e.seed)) / 11 * TAU
        spray(cos(a) * r * .55, sin(a) * r * .55, a, r * (.38 + .34 * hash(i, e.seed + d)), .3, e.seed + i * 3 + d // 2, i % 3 == 0 and GOLDEN[2] or LICK, whole(k * 1.4))
    end
    paint(0, 0, r * 1.035, r * 1.035, e.seed, e.tear, { 20, 220, 120 }, whole(k * 1.4))
    paint(0, 0, r, r, e.seed, e.tear, { 190, 255, 240 }, whole(k * 1.4), whole(k * 1.4), { 40, 250, 214 })
end

------------------------------------------------------------------------------------------------------------------------
-- Stone: real tumbling lumps, three flat tones and an ink line
------------------------------------------------------------------------------------------------------------------------

local FACES = { { 1, 2, 4 }, { 1, 4, 3 }, { 5, 6, 8 }, { 5, 8, 7 }, { 1, 2, 6 }, { 1, 6, 5 }, { 3, 4, 8 }, { 3, 8, 7 }, { 1, 3, 7 }, { 1, 7, 5 }, { 2, 4, 8 }, { 2, 8, 6 } }
local STONE = { { 206, 200, 218 }, { 132, 126, 158 }, { 70, 64, 98 } }
local function new_stone(e, i, s)
    local a = random() * TAU
    local q = e.spread * (e.float and .5 + random() or .3 + .4 * random())
    local size = e.size * (.3 + 1.0 * random() ^ 2)
    s.x, s.y, s.z = cos(a) * q, e.float and -size or 0, sin(a) * q
    local kick = e.spread * .055 * (.4 + random())
    s.vx, s.vy, s.vz = e.float and 0 or cos(a) * kick, e.up * (.55 + .75 * random()), e.float and 0 or sin(a) * kick
    s.p, s.q, s.dp, s.dq = random() * TAU, random() * TAU, (random() - .5) * .5, (random() - .5) * .4
    s.age = 0
    s.v = {}
    -- A block with broken corners: longer one way, tapering, no two alike.
    local lx, ly, lz, taper = size * (.45 + .45 * random()), size * (.6 + .8 * random()), size * (.35 + .4 * random()), .35 + .6 * random()
    for k = 0, 7 do
        local i1, j, l = k % 2 * 2 - 1, k // 2 % 2 * 2 - 1, k // 4 * 2 - 1
        local n = j > 0 and taper or 1
        s.v[k + 1] = { lx * i1 * n * (.7 + .5 * random()), ly * j * (.65 + .5 * random()), lz * l * n * (.7 + .5 * random()) }
    end
end
local function stones(e, t, u)
    local l = gLakituState.pos
    local w = {}
    for i, s in ipairs(e.stones) do
        if s.age then
            s.age = s.age + 1
            s.x, s.y, s.z, s.vy = s.x + s.vx, s.y + s.vy, s.z + s.vz, s.vy - e.fall
            s.p, s.q = s.p + s.dp, s.q + s.dq
            local shrink = clamp((e.life - t) / 6) * (e.float and clamp((26 - s.age) / 8) or 1)
            if e.float and s.age > 26 and t < e.life - 26 then new_stone(e, i, s) end
            if s.y > -160 and shrink > 0 then
                local cp, sp, cq, sq = cos(s.p), sin(s.p), cos(s.q), sin(s.q)
                for k = 1, 8 do
                    local v = s.v[k]
                    local y, z = v[2] * cp - v[3] * sp, v[2] * sp + v[3] * cp
                    local x = v[1] * cq + z * sq
                    w[k] = { x * shrink, y * shrink, (z * cq - v[1] * sq) * shrink }
                end
                for _, f in ipairs(FACES) do
                    if N + 6 > CAP then return end
                    local a, b, c = w[f[1]], w[f[2]], w[f[3]]
                    local ax, ay, az, bx, by, bz = b[1] - a[1], b[2] - a[2], b[3] - a[3], c[1] - a[1], c[2] - a[2], c[3] - a[3]
                    local nx, ny, nz = ay * bz - az * by, az * bx - ax * bz, ax * by - ay * bx
                    -- Outward whichever way the lump was squashed.
                    local flip = nx * (a[1] + b[1] + c[1]) + ny * (a[2] + b[2] + c[2]) + nz * (a[3] + b[3] + c[3]) < 0
                    if flip then nx, ny, nz, b, c = -nx, -ny, -nz, c, b end
                    local light = (nx * .4 + ny * .8 + nz * .45) / max(1, sqrt(nx * nx + ny * ny + nz * nz))
                    local r = (e.tones or STONE)[light > .42 and 1 or light > -.12 and 2 or 3]
                    for _, p in ipairs({ a, b, c }) do corner(s.x + p[1], s.y + p[2], s.z + p[3], r[1], r[2], r[3], 255) end
                    for _, p in ipairs({ a, c, b }) do
                        local far = 1 + 4.5 / max(6, sqrt(p[1] * p[1] + p[2] * p[2] + p[3] * p[3]))
                        corner(s.x + p[1] * far, s.y + p[2] * far, s.z + p[3] * far, INK[1], INK[2], INK[3], 255)
                    end
                end
            end
        end
    end
end

------------------------------------------------------------------------------------------------------------------------
-- Instant Transmission: he is drawn out into upright lines that shoot straight up and are gone
------------------------------------------------------------------------------------------------------------------------

local LINE = { 214, 244, 255 }
local function transmit(e, t, u, d)
    if e.back then u = 1 - u end                              -- arriving is the same thing run backward
    local n = 30
    local gone = clamp((u - .5) / .5)
    for i = 1, n do
        local h, g = hash(i, e.seed), hash(i, e.seed + 9)
        local x = (i - .5) / n * 2 - 1
        x = (x + (h - .5) * .08) * 122 * (1 - .45 * u)
        local body = 500 * (1 - .4 * (x / 122) ^ 2)               -- as tall as he is at that spot
        -- They stand the full length of him, then the feet let go and the whole line is drawn up after its tip.
        local a, b = body * mix(.12 * g, .55 + .75 * g, u * u), body * mix(.72 + .28 * h, 1.2 + .75 * h, u)
        if hash(i, d + e.seed) > .1 + .6 * gone then
            local w = (1.8 + 4.4 * g) * (1 - .6 * gone)
            local m, k = mix(a, b, .5), 255 * (1 - gone * .75)
            tri(x - w * 2.6, m, 0, x, a, 0, x, m, k * .55, LINE) tri(x + w * 2.6, m, 0, x, a, 0, x, m, k * .55, LINE)
            tri(x - w * 2.6, m, 0, x, b, 0, x, m, k * .55, LINE) tri(x + w * 2.6, m, 0, x, b, 0, x, m, k * .55, LINE)
            tri(x - w, m, k, x + w, m, k, x, a, k, WHITE) tri(x - w, m, k, x + w, m, k, x, b, k, WHITE)
        end
    end
end

------------------------------------------------------------------------------------------------------------------------
-- Water: thin sheets of it standing up in points, blue behind and white in front, that break into drops at the top
------------------------------------------------------------------------------------------------------------------------

local WATER = { { 92, 166, 222 }, { 190, 230, 250 }, { 246, 253, 255 } }
local function splash(e, t, u)
    local up = e.size * sin(pi * clamp(u) ^ .62)
    local a = 235 * clamp((1 - u) / .35)
    for pass = 1, 3 do
        local few = e.size < 300
        local n, thick = (few and 9 or 13) - pass * 2, (1.25 - pass * .3) * e.size * (few and 1.7 or 1)
        for i = 1, n do
            local h, g = hash(i, e.seed + pass * 7), hash(i, e.seed + pass * 7 + 3)
            local x = (i - .5) / n * 2 - 1
            local x0 = x * e.size * .5
            local tall = up * (1 - .5 * x * x) * (.55 + .75 * h) * (1.12 - pass * .14)
            local out = (x * .75 + e.lean) * tall * (.6 + .5 * g)
            lick(x0, -8, x0 + out * .2, tall * .4, x0 + out * .6, tall * .78, x0 + out * 1.1, tall, thick * .085, WATER[pass], a, WATER[min(3, pass + 1)])
        end
    end
    for i = 1, 14 do                                     -- drops
        local h, g = hash(i, e.seed + 41), hash(i, e.seed + 47)
        local x = ((h * 2 - 1) * .9 + e.lean) * e.size * (.4 + u)
        local y = e.size * (.5 + .9 * g) * 3.4 * u * (1.12 - u)
        local r = e.size * (.012 + .02 * hash(i, 5))
        tri(x - r, y, a, x + r, y, a, x, y + r * 2.6, a, WATER[3]) tri(x - r, y, a, x, y - r * 1.2, a, x + r, y, a, WATER[2])
    end
end

------------------------------------------------------------------------------------------------------------------------
-- A crater, as the film draws one in rock (57:17): a flat round floor, a black crescent of shadow under one lip, and sharp
-- cracks out from the middle that branch. It only darkens what it lies on, so it is made of that wall or that ground, and its
-- rim stops where they do.
------------------------------------------------------------------------------------------------------------------------

local soil = {
    earth={{37,26,22},{78,48,30},{110,65,34},{146,93,52},{189,139,73},{219,167,81}},
    granite={{18,23,34},{46,51,62},{77,84,97},{100,110,120},{153,163,176},{192,203,210}},
    basalt={{5,10,17},{11,27,30},{13,42,40},{18,71,46},{47,116,59},{100,180,91}},
    sand={{58,29,19},{106,59,38},{155,95,51},{184,132,66},{218,171,113},{248,221,153}},
    lava={{34,16,18},{57,24,26},{112,49,37},{166,56,20},{220,81,10},{255,164,35}},
    ice={{10,61,82},{43,93,125},{79,140,178},{122,187,210},{191,232,252},{246,255,255}}
}

local function terrain()
    local l = gNetworkPlayers[0].currLevelNum
    if l == LEVEL_SSL then return soil.sand end
    if l == LEVEL_CCM or l == LEVEL_SL then return soil.ice end
    if l == LEVEL_LLL or l == LEVEL_BITFS then return soil.lava end
    if l == LEVEL_BOWSER_1 or l == LEVEL_BOWSER_2 or l == LEVEL_BOWSER_3 or l == LEVEL_BITS then return soil.basalt end
    if l == LEVEL_CASTLE_GROUNDS or l == LEVEL_BOB or l == LEVEL_THI or l == LEVEL_TTM then return soil.earth end
    return soil.granite
end
local function fracture(e,t)
    local material, SPOKES = e.material, #e.Q
    local burst=out_ease((t+1)/5)
    local a=255*clamp((e.life-t)/14)
    local size=e.size
    local function q(i) return e.Q[i%SPOKES+1] end
    local function hash_at(i,j) return hash(i%SPOKES, j+floor(e.size)) end
    local function pt(i,r,h)
        local k=floor(i)
        local b,c=q(k),q(k+1)
        local u=i-k
        local scale=r*burst*(.91+.067*sin(i*6.283/SPOKES*3)+.048*cos(i*6.283/SPOKES*7))
        return {mix(b[1],c[1],u)*scale,mix(b[2],c[2],u)*scale+4+h*burst*size,mix(b[3],c[3],u)*scale}
    end
    local function vertex(v,k,opacity)
        local c=material[k]
        corner(v[1],v[2],v[3],c[1],c[2],c[3],a*opacity)
    end
    local function face(x,y,z,k,opacity,k2,k3)
        if N+3>CAP then return end
        if (y[3]-x[3])*(z[1]-x[1]) < (y[1]-x[1])*(z[3]-x[3]) then
            y,z,k2,k3=z,y,k3,k2
        end
        vertex(x,k,opacity) vertex(y,k2 or k,opacity) vertex(z,k3 or k,opacity)
    end
    local function plate(x,y,z,v,k,j,opacity)
        face(x,y,z,k,opacity) face(y,v,z,j or k,opacity)
    end
    local function fault(i,r,width,j,s,height,offset,color)
        local x,y=pt(i,r,height),pt(j,s,height)
        local dx,dz=y[1]-x[1],y[3]-x[3]
        local l=sqrt(dx*dx+dz*dz)
        if l<.001 then return end
        local function side(v,w)
            local d=(offset+w)*size/l
            return {v[1]-dz*d,v[2],v[3]+dx*d}
        end
        plate(side(x,0),side(x,width),side(y,0),side(y,.44*width),color,color,.93)
    end
    local mid=pt(0,0,0)
    for i=0,SPOKES-1 do
        local function depth(j) return .62+.15*hash_at(j,23)+.05*sin(j*.92) end
        local function rim(j) return .82+.13*hash_at(j,41) end
        local function height(j) return .014+.056*hash_at(j,64)^1.7 end
        local d,b=depth(i),depth(i+1)
        local l,r=rim(i),rim(i+1)
        local h,g=height(i),height(i+1)
        local v1,v2=pt(i,d,.001),pt(i+1,b,.001)
        local p1,p2=pt(i,l,h),pt(i+1,r,g)
        local o1,o2=pt(i,1.09,.002),pt(i+1,1.09,.002)
        local light=cos(i/SPOKES*TAU+.67)
        face(mid,v1,v2,1,.89,2,2)
        local c=(light>.3 and 3 or 2)
        plate(v1,v2,p1,p2,c,c+floor(hash_at(i,34)*1.7),.96)
        plate(p1,p2,o1,o2,4+(light<-.33 and 1 or 0),3+floor(hash_at(i,82)*2),.93)
        -- Slivers on the exposed edge pick up grazing light. Leave sections dark.
        if hash_at(i,56)>.24 then
            face(pt(i,l,h+.002),pt(i+1,r,g+.002),pt(i+.38,mix(l,r,.38)+.044,mix(h,g,.38)-.001),6,.84)
        end
        local cut=pt(i+.21,d+.01,.003)
        face(v1,cut,p1,1,.85)
        -- Splintered caps, exposed undersides and slanting striations follow
        -- the projected surface of the rim instead of sitting on the image.
        local function breakstone(j,rg,sz,span,hi)
            local z1,z2=rg-sz,rg+sz
            local l0=pt(j,z1,.003)
            local l1=pt(j+span,z1+sz*.37,.003)
            local r0=pt(j-.18*span,z2,.003)
            local r1=pt(j+.72*span,z2+sz*.18,.003)
            local l2=pt(j+.05*span,z1-.008,hi*.83)
            local l3=pt(j+.86*span,z1+sz*.18,hi)
            local r2=pt(j-.02*span,z2-sz*.35,hi*.39)
            local r3=pt(j+.81*span,z2-sz*.07,hi*.36)
            plate(l0,l1,l2,l3,1,2,1)
            plate(l0,r0,l2,r2,2,3,1)
            plate(l1,r1,l3,r3,3,2,1)
            plate(r0,r1,r2,r3,1,2,1)
            plate(l2,l3,r2,r3,4,light>.04 and 3 or 5,1)
            local function line(v,w,k)
                return {mix(v[1],w[1],k),mix(v[2],w[2],k)+1,mix(v[3],w[3],k)}
            end
            face(l2,l3,line(l3,r3,.065),6,.98)
            face(line(l2,l3,.18),line(l2,l3,.24),line(l2,r2,.73),2,.81)
            face(line(l2,l3,.34),line(l2,l3,.36),line(l2,r2,.77),1,.69)
        end
        if hash_at(i,51)>.28 then
            breakstone(i-.02,.844+.097*hash_at(i,50),.048+.048*hash_at(i,37),.64+hash_at(i,46)*.65,.043+.063*hash_at(i,11))
        end
        for m=1,1+(i%4==0 and 1 or 0) do
            local s=.005+.027*hash_at(i,m+26)^2
            breakstone(i+.77*hash_at(i,m+47),1.04+hash_at(i,m+36)*.22,s,s*14,s*1.43)
        end
        if i%3==1 then
            local f,k=.048,i+.8
            for n=1,4 do
                local r2=f+.09+.08*hash_at(i,88+n)
                local j=k+(hash_at(i,96+n)-.5)*(2.5-.2*n)
                fault(k,f,.012/n,j,r2,.004,0,1)
                if n==3 then fault(k,f,.006,k-1.33,r2+.042,.005,0,1) end
                k,f=j,r2
            end
        end
        if hash_at(i,81)>.65 then
            local f,k=1.03,i+.07
            for n=1,4 do
                local r2=f+.013+.126*hash_at(i,43+n)
                local j=k+(hash_at(i,n+14)-.47)*.86
                fault(k,f,.013/n,j,r2,.003,0,1)
                if n==2 then fault(k,f,.004,k+.57,r2+.03,.004,0,1) end
                k,f=j,r2
            end
        end
    end
end

local SPOKES = 26
local BED, LIP, HOLE = { 34, 24, 52 }, { 255, 250, 255 }, { 20, 14, 28 }
local function crater(e, t)
    local k = out_ease((t + 1) / 4)
    local a = 255 * clamp((e.life - t) / 14)
    local Q = e.Q
    -- A spot on it: how far along spoke i (which may be between two), and how far it stands off the surface.
    local function at(i, f, off)
        i = i % SPOKES
        local j = floor(i)
        local w, p, q = i - j, Q[j + 1], Q[(j + 1) % SPOKES + 1]
        local x, y, z = mix(p[1], q[1], w) * f * k, mix(p[2], q[2], w) * f * k, mix(p[3], q[3], w) * f * k
        off = off + e.clear
        return x + e.nx * off, y + e.ny * off, z + e.nz * off
    end
    local function face(i1, f1, i2, f2, i3, f3, off, c, a)
        if N + 3 > CAP then return end
        local x, y, z = at(i1, f1, off) corner(x, y, z, c[1], c[2], c[3], a)
        x, y, z = at(i2, f2, off) corner(x, y, z, c[1], c[2], c[3], a)
        x, y, z = at(i3, f3, off) corner(x, y, z, c[1], c[2], c[3], a)
    end
    local function crack(i1, f1, w1, i2, f2, w2)       -- w: half its width, as a share of the whole
        local ax, ay, az = at(i1, f1, 11)
        local bx, by, bz = at(i2, f2, 11)
        local dx, dy, dz = bx - ax, by - ay, bz - az
        local sx, sy, sz = dy * e.nz - dz * e.ny, dz * e.nx - dx * e.nz, dx * e.ny - dy * e.nx
        local d = e.size / max(1, sqrt(sx * sx + sy * sy + sz * sz))
        if N + 6 > CAP then return end
        local p, q = w1 * d * 1.7, w2 * d * 1.7
        corner(ax + sx * p, ay + sy * p, az + sz * p, 24, 18, 30, a) corner(ax - sx * p, ay - sy * p, az - sz * p, 24, 18, 30, a) corner(bx + sx * q, by + sy * q, bz + sz * q, 24, 18, 30, a)
        corner(ax - sx * p, ay - sy * p, az - sz * p, 24, 18, 30, a) corner(bx - sx * q, by - sy * q, bz - sz * q, 24, 18, 30, a) corner(bx + sx * q, by + sy * q, bz + sz * q, 24, 18, 30, a)
    end
    for i = 0, SPOKES - 1 do
        local o1, o2 = 1.05 + .1 * hash(i, e.seed), 1.05 + .1 * hash((i + 1) % SPOKES, e.seed)
        face(i, 1, i + 1, 1, i, o1, 5, LIP, a * .42) face(i + 1, 1, i + 1, o2, i, o1, 5, LIP, a * .42)
        face(i, 0, i, 1, i + 1, 1, 5, BED, a * .4)
        local s1, s2 = max(0, cos(i / SPOKES * TAU - e.dark)) ^ .7 * .24, max(0, cos((i + 1) / SPOKES * TAU - e.dark)) ^ .7 * .24
        if s1 + s2 > 0 then face(i, 1, i + 1, 1, i, 1 - s1, 8, HOLE, a * .92) face(i + 1, 1, i + 1, 1 - s2, i, 1 - s1, 8, HOLE, a * .92) end
        crack(i, 1, .006, i + 1, 1, .006)
    end
    local arms = 9
    local last
    for n = 0, arms do
        local i = (n % arms + .7 * hash(n % arms, e.seed + 4)) * SPOKES / arms
        local bend = {}
        local f, w, j = .02, .024, i
        for g = 1, 4 do
            local f2, j2 = f + .2 + .1 * hash(n % arms * 7 + g, e.seed), j + (hash(n % arms * 5 + g, e.seed + 8) - .5) * 2.1 / g
            crack(j, f, w, j2, f2, w * .7)
            f, w, j = f2, w * .7, j2
            bend[g] = { j, f }
        end
        if last and hash(n, e.seed + 12) > .2 then     -- slabs: some arms are joined by a crack across
            local p, q = last[1 + floor(2.9 * hash(n, e.seed + 13))], bend[1 + floor(2.9 * hash(n, e.seed + 14))]
            local j2 = q[1] < p[1] and q[1] + SPOKES or q[1]
            local mj, mf = mix(p[1], j2, .5), mix(p[2], q[2], .5) + .06
            crack(p[1], p[2], .012, mj, mf, .01) crack(mj, mf, .01, j2, q[2], .007)
        end
        last = bend
    end
end

------------------------------------------------------------------------------------------------------------------------
-- What main.lua calls
------------------------------------------------------------------------------------------------------------------------

BrolyFx = {}
local function toward(x, y, z, out)
    local l = gLakituState.pos
    local dx, dy, dz = l.x - x, l.y - y, l.z - z
    local d = max(1, sqrt(dx * dx + dy * dy + dz * dz))
    out = min(out, d * .3)
    return x + dx / d * out, y + dy / d * out, z + dz / d * out
end
function BrolyFx.aura(m, follow)
    local e = draw("wide", 2, 0, 0, 0, 1e9, aura, { m = m, follow = follow, rise = 0, power = 1, full = 1, reach = 1, drag = 0, fx = 0, fy = 1, dx = 0, dz = 1, twos = m.playerIndex == 0 and 1 or 2,      -- other players' every second frame: a full room costs half
        S = {}, T = {}, L = {}, R = {}, C = {}, LX = {}, LY = {}, LD = {}, RX = {}, RY = {}, RD = {} })
    e.x = nil                                      -- it goes where he goes
    -- Up close it takes more hairs than one sheet holds. Only his own player's gets them.
    e.parts = m.playerIndex == 0 and (BrolyFx.parts or 1) or 0
    for i = 1, e.parts + (m.playerIndex == 0 and 1 or 0) do
        local q = draw("wide", 2, 0, 0, 0, 1e9, aura_part, { whole = e, part = i, front = i > e.parts, twos = 1 })
        q.x = nil
        q.follow = function(o, self)
            local a = e.anchor
            if e.gone then self.stop = true return end
            if not a then return end
            local out = self.front and min(a.far * .6, 330) or e.shift - i * 2
            o.oPosX, o.oPosY, o.oPosZ = a.x + a.dx / a.far * out, a.y + a.dy / a.far * out + a.chest * out / a.far, a.z + a.dz / a.far * out
            self.scale = 1 - out / a.far
        end
    end
    return e
end
function BrolyFx.ball(x, y, z, r)
    local e = draw("wide", 0, x, y, z, 1e9, ball, { r = r, twos = 1 })
    if e.gone then e = draw("small", 0, x, y, z, 1e9, ball, { r = r, twos = 1 }) end
    return e
end
-- Where the ball stands, and the ground under it. The caller moves r and fade.
local function round_him(m, x, y, z, r)
    local n = m.floor and m.floor.normal
    return { x = x, y = y, z = z, r = r, ground = m.floorHeight, nx = n and n.x or 0, ny = n and n.y or 1, nz = n and n.z or 0 }
end
local function sheet_of(kind, a, life, f, more)
    local e = draw(kind, 2, a.x, a.y, a.z, life, f, { flat = true, r = a.r, of = a, twos = 1 })
    e.follow = function(o)
        if more and e.t > 0 then more() end
        e.r, e.fade, e.stop = a.r, a.fade, a.stop
    end
end
function BrolyFx.orb(m, x, y, z, r)
    local a = round_him(m, x, y, z, r)
    sheet_of("wide", a, 1e9, orb) sheet_of("small", a, 1e9, orb_rings) sheet_of("small", a, 1e9, footing) sheet_of("small", a, 1e9, sheen)
    return a
end
-- Let go, it swells over everything near and is gone (48:29).
function BrolyFx.wave(m, x, y, z, from, to)
    local a, t = round_him(m, x, y, z, from), 0
    sheet_of("wide", a, 11, orb, function() t = t + 1 a.r, a.fade = mix(from, to, out_ease(t / 11)), 1 - t / 11 end)
end
function BrolyFx.rings(x, y, z, from, to, life, count) return draw("small", 0, x, y, z, life, rings, { from = from, to = to, count = count, twos = 1 }) end
-- The giant ball's shell is world geometry. Its hot rim follows the viewing
-- angle, while the shock front stays flat on the ground when the camera turns.
local function detonation(e, t, u)
    local l = gLakituState.pos
    local dx, dy, dz = l.x - e.x, l.y - e.y, l.z - e.z
    local distance = max(1, sqrt(dx*dx + dy*dy + dz*dz))
    local r = e.radius * (.24 + .76 * out_ease((t + 1) / 14) + .08 * u)
    local k = clamp((1 - u) * 2.1) * clamp(distance / (r * 1.25))
    local function point(a, b)
        local y, x, z = sin(b), cos(a) * cos(b), sin(a) * cos(b)
        local edge = abs((x * dx + y * dy + z * dz - r) / distance)
        local rim = clamp(1 - edge * 3.3)
        local core = clamp((edge - .5) * 2.4 + 1.5 - .19 * t)
        local white = max(core, rim^2)
        return { x*r, y*r, z*r, 12 + 242 * white, 134 + 120 * white, k * (85 + 160 * max(rim,core)) }
    end
    local function put(p) corner(p[1], p[2], p[3], p[4], 255, p[5], p[6]) end
    local start = e.ground and 0 or -pi/2
    local low, high = {}, {}
    for i = 0, 56 do low[i] = point(i*TAU/56, start) end
    for j = 1, 12 do
        local d = mix(start, pi/2, j/12)
        for i = 0, 56 do high[i] = point(i*TAU/56, d) end
        for i = 0, 55 do
            put(low[i]) put(low[i+1]) put(high[i])
            put(low[i+1]) put(high[i+1]) put(high[i])
        end
        low, high = high, low
    end
    if not e.ground then return end
    local function front(a, f, v)
        local q = r * (1.04 + .88 * u) * f
        corner(cos(a)*q, 7, sin(a)*q, 48+190*v, 255, 152+99*v, 245*k*v)
    end
    for i = 0, 63 do
        local a, b = i*TAU/64, (i+1)*TAU/64
        for j = 1, 3 do
            local p, q = j == 1 and .80 or j == 2 and .986 or 1, j == 1 and .986 or j == 2 and 1 or 1.11
            local v, w = j == 1 and 0 or 1, j == 3 and 0 or 1
            front(a,p,v) front(b,p,v) front(a,q,w)
            front(b,p,v) front(b,q,w) front(a,q,w)
        end
    end
end
function BrolyFx.detonate(x,y,z,r,floorMarked)
    local floorY = find_floor_height(x,y+80,z)
    local ground = floorY > -10000 and abs(y-floorY) < r * .75
    if ground then
        y = floorY + 10
        local floor = collision_find_floor(x,y+80,z)
        if not floorMarked and floor and not floor.object and floor.normal.y > .97 then
            BrolyFx.crater(x,floorY,z,floor.normal.x,floor.normal.y,floor.normal.z, r*.56)
        end
    end
    local e = draw("wide",2,x,y,z,26,detonation,{flat=true,twos=1,radius=r,ground=ground})
    if e.gone then return BrolyFx.rings(x,y+100,z,r*.32,r*1.6,22,3) end
    return e
end
function BrolyFx.transmit(x, y, z, back) return draw("small", 2, x, y, z, 11, transmit, { twos = 1, back = back }) end
function BrolyFx.stones(x, y, z, n, size, spread, up, tones)
    if not tones then
        local stone = terrain()
        tones = { stone[5], stone[3], stone[1] }
    end
    local e = { size = size, spread = spread, up = up, fall = 3.1, stones = {}, twos = 1, tones = tones }
    for i = 1, min(n, 10) do e.stones[i] = {} new_stone(e, i, e.stones[i]) end
    return draw("small", 1, x, y, z, 34, stones, e)
end
-- Pieces of the ground lifting off around him for as long as he strains.
function BrolyFx.lift(x, y, z, life)
    local e = { size = 26, spread = 330, up = 9, fall = 0, float = true, stones = {}, twos = 1 }
    for i = 1, 10 do e.stones[i] = {} new_stone(e, i, e.stones[i]) e.stones[i].age = -i * 2 end
    return draw("small", 1, x, y, z, life, stones, e)
end
function BrolyFx.dust(x, y, z, size, wait)
    return draw("puff", 0, x, y, z, 24, cloud, { size = size, wide = 1.35, high = .42, lift = .3, fat = 1.1, skirt = true, tones = POWDER, wait = wait })
end
-- Water thrown up, by a landing in it or by the wind of his flight over it.
function BrolyFx.spray(x, y, z, size, lean) return draw("small", 2, x, y, z, 13, splash, { size = size, lean = lean or 0, twos = 1 }) end
function BrolyFx.smoke(x, y, z, size)
    return draw("puff", 0, x, y, z, 26, cloud, { size = size, wide = 1, high = .9, lift = .6, fat = 1.1, tones = PURPLE })
end
function BrolyFx.explosion(x, y, z, size)
    local cx, cy, cz = toward(x, y, z, size * .9)
    local floor_y = find_floor_height(cx, cy + 100, cz)
    local ground = floor_y > -10000 and cy - floor_y or nil
    BrolyFx.rings(cx, cy, cz, size * .5, size * 3.4, 14, 1)
    draw("puff", 0, cx, cy, cz, 12, blast, { size = size, wait = 1 })
    draw("small", 0, cx, cy, cz, 36, streamers, { size = size * 1.2, wait = 5 })
    draw("fire", 0, cx, cy, cz, 58, cloud, { size = size * 1.25, wide = 1.05, high = .94, lift = .3, fire = true, ground = ground, wait = 4 })
    draw("small", 0, cx, cy, cz, 40, grit, { size = size * 1.3, wait = 5 })
    draw("small", 0, cx, cy, cz, 5, star, { size = size, tint = CYAN, twos = 1 })
end
-- Craters stay a while, four at a time: the oldest gives way.
local craters = {}
function BrolyFx.crater(x, y, z, nx, ny, nz, size)
    local ground = ny > .6
    local ux, uy, uz = nz, 0, -nx
    if ground then ux, uy, uz = ny, -nx, 0 end
    local d = max(.01, sqrt(ux * ux + uy * uy + uz * uz))
    ux, uy, uz = ux / d, uy / d, uz / d
    local vx, vy, vz = ny * uz - nz * uy, nz * ux - nx * uz, nx * uy - ny * ux
    -- The far lip is the one whose shadow shows on the ground; on a wall it is the upper one.
    local l = gLakituState.pos
    local fx, fy, fz = x - l.x, y - l.y, z - l.z
    local dark = ground and math.atan(fx * vx + fy * vy + fz * vz, fx * ux + fy * uy + fz * uz) or math.atan(vy, uy) - .5
    local Q, whole_rim
    -- Near a corner or a drop it moves over to where there is room for all of it.
    for try = 1, 3 do
        Q, whole_rim = {}, 0
        for i = 1, SPOKES do
            local a = (i - 1) / SPOKES * TAU
            local c, s = cos(a) * size * (.95 + .08 * random()), sin(a) * size * (.95 + .08 * random())
            local px, py, pz = ux * c + vx * s, uy * c + vy * s, uz * c + vz * s
            local spot = { nx * 4, ny * 4, nz * 4 }
            for _, f in ipairs({ 1, .8, .6, .4, .2 }) do
                local qx, qy, qz = x + px * f, y + py * f, z + pz * f
                if ground then
                    local h = find_floor_height(qx, qy + size * .4, qz)
                    if abs(h - qy) < size * .35 then spot, whole_rim = { px * f, h - y, pz * f }, whole_rim + f break end
                else
                    local ray = BrolyRay(qx + nx * 50, qy + ny * 50, qz + nz * 50, -nx * 80, -ny * 80, -nz * 80)
                    if ray and ray.surface then
                        local r = ray.surface.normal
                        if r.x * nx + r.y * ny + r.z * nz > .85 then spot, whole_rim = { ray.hitPos.x - x, ray.hitPos.y - y, ray.hitPos.z - z }, whole_rim + f break end
                    end
                end
            end
            Q[i] = spot
        end
        if whole_rim > SPOKES * .9 or try == 3 then break end
        local mx, my, mz = 0, 0, 0
        for i = 1, SPOKES do mx, my, mz = mx + Q[i][1] / SPOKES, my + Q[i][2] / SPOKES, mz + Q[i][3] / SPOKES end
        x, y, z = x + mx * 1.5, y + (ground and 0 or my * 1.5), z + mz * 1.5
        if ground then y = find_floor_height(x, y + 100, z) end
    end
    if whole_rim < SPOKES * .45 then return end        -- too narrow a ledge to hold one
    while #craters >= 4 do
        craters[1].stop = true
        table.remove(craters, 1)
    end
    -- Keep the thin wall mark on vertical faces and on narrow or steep ledges.
    local e
    local raised = ground and ny > .97 and whole_rim > SPOKES * .92
    if raised then
        for _, p in ipairs(Q) do if abs(p[2]) > size * .10 then raised = false break end end
    end
    if raised then
        e = draw("wide", 1, x, y, z, 260, fracture, { size = size, Q = Q, material = terrain(), twos = 1 })
    end
    if not e or e.gone then
        e = draw("small", 2, x, y, z, 260, crater, { flat = true, nx = nx, ny = ny, nz = nz, size = size, Q = Q, dark = dark, twos = 1,
            clear = ground and 0 or 13 })
    end                 -- walls are often drawn a little in front of where they stop him
    -- Once it is there nothing about it moves, so it is drawn again only as it goes.
    e.follow = function(_, c)
        c.twos = (c.t < 5 or c.t > c.life - 15) and 1 or 10000
        if c.t == c.life - 1 then for i = 1, #craters do if craters[i] == c then table.remove(craters, i) break end end end
    end
    craters[#craters + 1] = e
    return e
end
