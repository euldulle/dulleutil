--[[
  Régulateur — L. Leroy & Cie style observatory regulator clock for Conky
  Aged brass bezel, weathered silvered dial, radial Roman numerals,
  seconds dial under XII, blued-steel Breguet hands.
  The dial is rendered once and cached; only the hands are redrawn each tick.
]]

require 'cairo'
pcall(require, 'cairo_xlib')   -- needed on Conky >= 1.18, harmless before

-- ================= SETTINGS =================
local FONT       = "EB Garamond"   -- any installed font; "serif" = system default
-- Roman numerals (drawn as engraved vector letters, not with the font)
local NUM_HEIGHT = 0.135    -- letter height, relative to the dial radius
local NUM_WIDTH  = 0.85     -- width factor (< 1 = narrower)
local NUM_STEM   = 0.15     -- thick stroke width, relative to letter height
local NUM_HAIR   = 0.35     -- THINNESS of the right-hand diagonal of V and X,
                            --   as a fraction of the thick stroke (0.2 = hairline, 1 = same)
local NUM_SERIF  = 0.08     -- serif overhang, relative to letter height
local NUM_GAP    = 0.04     -- space between letters of a numeral
local NUM_RADIUS = 0.77     -- distance of the numerals' centres from the dial centre
-- hands, lengths relative to the dial radius (seconds: relative to the seconds dial)
local HOUR_LEN   = 0.70
local MIN_LEN    = 0.94
local SEC_LEN    = 0.90     -- seconds hand length, relative to the seconds dial radius
-- main minute track
local MIN_TICK   = 0.022    -- tick length = gap between the two rings
-- seconds dial  (ticks, numerals and hand all scale with SEC_DIAL_SIZE)
local SEC_DIAL_SIZE  = 0.30   -- seconds dial radius, relative to the main dial radius
local SEC_DIAL_POS   = 0.36   -- distance of its centre above the main centre
local SEC_HAND_WIDTH = 1.0    -- seconds hand thickness / moon size multiplier
local SEC_NUM_SIZE = 0.054  -- size of the 10..60 numerals
local SEC_TICK     = 0.028  -- ordinary ticks (= gap between the two rings)
local SEC_TICK5    = 0.090  -- long ticks at 5, 15, 25 ... s
-- signature
local MAKER      = "L. LEROY & C"
local MAKER_SUP  = "ie"
local CITY       = "PARIS"
local TEXT_TRACK = 0.20     -- letter spacing of the signature
-- colours & finish
local INK        = {0.10, 0.09, 0.08}
local DIAL_IN    = {0.90, 0.88, 0.83}   -- old silvering, centre
local DIAL_OUT   = {0.76, 0.73, 0.67}   -- old silvering, rim
local WEATHER    = 1.0      -- dial ageing: 0 = pristine, 1 = normal wear, 2 = heavily aged
local BEZEL_WEAR = 0.25     -- tarnish on the brass bezel (0 = mirror polish)
local BEZEL_GLINT = 1.0     -- strength of the mirror-like reflection lines (0 = none)
local GLASS      = 0.10     -- crystal reflection strength (0 = none)
-- ============================================

local PI2 = 2 * math.pi
local ROMAN = {"I","II","III","IIII","V","VI","VII","VIII","IX","X","XI","XII"}
local STATIC, STATIC_W, STATIC_H = nil, 0, 0

local function rgb(cr, c, a) cairo_set_source_rgba(cr, c[1], c[2], c[3], a or 1) end
local function circle(cr, x, y, r) cairo_new_sub_path(cr); cairo_arc(cr, x, y, r, 0, PI2) end
local function rnd(a, b) return a + math.random() * (b - a) end

local function stops(p, list)
    for _, s in ipairs(list) do
        cairo_pattern_add_color_stop_rgba(p, s[1], s[2], s[3], s[4], s[5] or 1)
    end
    return p
end

---------------------------------------------------------------- text
local EXT
local function ext(cr, txt)
    if not EXT then
        EXT = cairo_text_extents_t:create()
        if tolua then tolua.takeownership(EXT) end
    end
    cairo_text_extents(cr, txt, EXT)
    return EXT
end

local function chars(s)
    local t = {}
    for c in s:gmatch("[%z\1-\127\194-\244][\128-\191]*") do t[#t + 1] = c end
    return t
end

local function set_font(cr, size)
    cairo_select_font_face(cr, FONT, CAIRO_FONT_SLANT_NORMAL, CAIRO_FONT_WEIGHT_NORMAL)
    cairo_set_font_size(cr, size)
end

-- width of a tracked string (font must be set)
local function tracked_width(cr, cs, size, track)
    local w = 0
    for i, c in ipairs(cs) do
        w = w + ext(cr, c).x_advance
        if i < #cs then w = w + track * size end
    end
    return w
end

-- draw text centred on (x, y) with letter spacing and x/y scaling
local function text_tracked(cr, txt, x, y, size, track, sx, sy)
    track, sx, sy = track or 0, sx or 1, sy or 1
    set_font(cr, size)
    local cs = chars(txt)
    local total = tracked_width(cr, cs, size, track)
    local e = ext(cr, txt)
    local base = -e.height / 2 - e.y_bearing
    cairo_save(cr); cairo_translate(cr, x, y); cairo_scale(cr, sx, sy)
    local px = -total / 2
    for _, c in ipairs(cs) do
        cairo_move_to(cr, px, base); cairo_show_text(cr, c)
        px = px + ext(cr, c).x_advance + track * size
    end
    cairo_restore(cr)
end

---------------------------------------------------------------- Roman numerals
local function poly(cr, p)
    cairo_move_to(cr, p[1], p[2])
    for i = 3, #p, 2 do cairo_line_to(cr, p[i], p[i + 1]) end
    cairo_close_path(cr); cairo_fill(cr)
end

local function glyph_width(g)
    if g == "I" then return NUM_STEM + 2 * NUM_SERIF end
    if g == "V" then return .64 end
    return .66                                  -- X
end

-- one letter in unit space (height 1, top at y = 0) starting at x0
local function glyph(cr, g, x0)
    local s  = NUM_STEM * 1.15                  -- thick (diagonals are a bit wider horizontally)
    local t  = NUM_STEM * NUM_HAIR * 1.15       -- thin
    local e  = NUM_SERIF
    local sh = math.max(NUM_STEM * NUM_HAIR * .8, .025)   -- serif thickness
    local w  = glyph_width(g)
    if g == "I" then
        poly(cr, {x0 + e, 0, x0 + e + NUM_STEM, 0, x0 + e + NUM_STEM, 1, x0 + e, 1})
        poly(cr, {x0, 0, x0 + w, 0, x0 + w, sh, x0, sh})
        poly(cr, {x0, 1 - sh, x0 + w, 1 - sh, x0 + w, 1, x0, 1})
    elseif g == "V" then
        local L, R, c = x0 + e, x0 + w - e, x0 + w / 2
        poly(cr, {L, 0, L + s, 0, c + s * .3, 1, c - s * .3, 1})                 -- thick, left
        poly(cr, {R - t, 0, R, 0, c + s * .3, 1, c + s * .3 - t, 1})             -- thin, right
        poly(cr, {L - e, 0, L + s + e * .7, 0, L + s + e * .7, sh, L - e, sh})
        poly(cr, {R - t - e * .7, 0, R + e, 0, R + e, sh, R - t - e * .7, sh})
    else
        local L, R = x0 + e, x0 + w - e
        poly(cr, {L, 0, L + s, 0, R, 1, R - s, 1})                               -- thick, from top-left
        poly(cr, {R - t, 0, R, 0, L + t, 1, L, 1})                               -- thin, from top-right
        poly(cr, {L - e * .8, 0, L + s + e * .6, 0, L + s + e * .6, sh, L - e * .8, sh})
        poly(cr, {R - t - e * .6, 0, R + e * .8, 0, R + e * .8, sh, R - t - e * .6, sh})
        poly(cr, {L - e * .8, 1 - sh, L + t + e * .6, 1 - sh, L + t + e * .6, 1, L - e * .8, 1})
        poly(cr, {R - s - e * .6, 1 - sh, R + e * .8, 1 - sh, R + e * .8, 1, R - s - e * .6, 1})
    end
    return w
end

-- a numeral turning with the dial, letter bottoms toward the centre
local function roman(cr, txt, cx, cy, r, a, H)
    local total = 0
    for i = 1, #txt do total = total + glyph_width(txt:sub(i, i)) end
    total = total + NUM_GAP * (#txt - 1)
    cairo_save(cr)
    cairo_translate(cr, cx, cy); cairo_rotate(cr, a); cairo_translate(cr, 0, -r)
    cairo_scale(cr, H * NUM_WIDTH, H); cairo_translate(cr, -total / 2, -.5)
    local x = 0
    for i = 1, #txt do x = x + glyph(cr, txt:sub(i, i), x) + NUM_GAP end
    cairo_restore(cr)
end

---------------------------------------------------------------- dial parts
local function ticks(cr, cx, cy, r, n, every, len, len_maj, w, w_maj)
    for i = 0, n - 1 do
        local a = i * PI2 / n
        local maj = (i % every == 0)
        local l = maj and len_maj or len
        local s, c = math.sin(a), -math.cos(a)
        cairo_set_line_width(cr, maj and w_maj or w)
        cairo_move_to(cr, cx + r * s, cy + r * c)
        cairo_line_to(cr, cx + (r - l) * s, cy + (r - l) * c)
        cairo_stroke(cr)
    end
end

local function blotches(cr, cx, cy, r_in, r_out, n, col, amin, amax, smin, smax)
    for _ = 1, n do
        local a, r = rnd(0, PI2), math.sqrt(rnd(r_in * r_in, r_out * r_out))
        local x, y, sz = cx + r * math.cos(a), cy + r * math.sin(a), rnd(smin, smax)
        local al = rnd(amin, amax) * WEATHER
        local g = stops(cairo_pattern_create_radial(x, y, 0, x, y, sz),
            {{0, col[1], col[2], col[3], al}, {.6, col[1], col[2], col[3], al * .5}, {1, col[1], col[2], col[3], 0}})
        cairo_set_source(cr, g); circle(cr, x, y, sz); cairo_fill(cr); cairo_pattern_destroy(g)
    end
end

local function specks(cr, cx, cy, rmax, n, col, amin, amax, smin, smax)
    for _ = 1, n do
        local a, r = rnd(0, PI2), math.sqrt(math.random()) * rmax
        cairo_set_source_rgba(cr, col[1], col[2], col[3], rnd(amin, amax) * math.min(WEATHER, 1.5))
        circle(cr, cx + r * math.cos(a), cy + r * math.sin(a), rnd(smin, smax)); cairo_fill(cr)
    end
end

local function scratches(cr, cx, cy, rmax, n, len)
    for _ = 1, n do
        local a, r = rnd(0, PI2), math.sqrt(math.random()) * rmax
        local x, y = cx + r * math.cos(a), cy + r * math.sin(a)
        local d, l = rnd(0, PI2), rnd(len * .3, len)
        if math.random() < .5 then cairo_set_source_rgba(cr, 1, 1, 1, .10 * WEATHER)
        else cairo_set_source_rgba(cr, .2, .18, .15, .07 * WEATHER) end
        cairo_set_line_width(cr, rnd(.4, .8))
        cairo_move_to(cr, x, y)
        cairo_curve_to(cr, x + l * .3 * math.cos(d), y + l * .3 * math.sin(d),
                           x + l * .7 * math.cos(d + .15), y + l * .7 * math.sin(d + .15),
                           x + l * math.cos(d + .1), y + l * math.sin(d + .1))
        cairo_stroke(cr)
    end
end

-- seconds dial centre, radius, and scale factor k (1 at the default size)
local function sec_geom(cx, cy, rd)
    local sr = rd * SEC_DIAL_SIZE
    return cx, cy - rd * SEC_DIAL_POS, sr, SEC_DIAL_SIZE / 0.20
end

-- polished brass colour ramp, v = 0 (dark reflection) .. 1 (white glare)
local BRASS = {{0, .30, .20, .06}, {.30, .66, .49, .20}, {.55, .90, .74, .40},
               {.78, 1.0, .91, .64}, {.92, 1.0, .97, .84}, {1, 1, 1, .96}}
local function brass(v)
    v = math.max(0, math.min(1, v))
    for i = 2, #BRASS do
        local a, b = BRASS[i - 1], BRASS[i]
        if v <= b[1] then
            local f = (v - a[1]) / (b[1] - a[1])
            return a[2] + (b[2] - a[2]) * f, a[3] + (b[3] - a[3]) * f, a[4] + (b[4] - a[4]) * f
        end
    end
    return 1, 1, .96
end

-- angular ("conic") shading of a turned ring: what makes metal read as metal.
-- phase = angle of the brightest reflection (cairo angles, y down: 5pi/4 = top-left)
local function conic_ring(cr, cx, cy, r1, r2, phase, n)
    n = n or 360
    local step = PI2 / n
    for i = 0, n - 1 do
        local a = i * step
        local v = .48 + .34 * math.cos(2 * (a - phase)) + .12 * math.cos(3 * a + 1.3 + phase)
                + .06 * math.cos(7 * a + .4)
        cairo_set_source_rgb(cr, brass(v))
        cairo_new_path(cr)
        cairo_arc(cr, cx, cy, r2, a - step * .6, a + step * .6)
        cairo_arc_negative(cr, cx, cy, r1, a + step * .6, a - step * .6)
        cairo_close_path(cr); cairo_fill(cr)
    end
end

-- thin, interrupted full-bright (or dark) circle: mirror reflection of the room
local function glints(cr, cx, cy, r, phase, width, bright)
    if BEZEL_GLINT <= 0 then return end
    cairo_set_line_width(cr, width)
    cairo_set_line_cap(cr, CAIRO_LINE_CAP_ROUND)
    local a = rnd(0, .3)
    while a < PI2 do
        local len, gap = rnd(.04, .45), rnd(.03, .22)
        local k = .5 + .5 * math.cos(2 * (a + len / 2 - phase))   -- strongest where the ring is lit
        if k > .2 then
            if bright then cairo_set_source_rgba(cr, 1, 1, .97, math.min(1, (.30 + .70 * k) * BEZEL_GLINT))
            else cairo_set_source_rgba(cr, .12, .07, .02, math.min(1, (.20 + .45 * k) * BEZEL_GLINT)) end
            cairo_arc(cr, cx, cy, r, a, a + len); cairo_stroke(cr)
        end
        a = a + len + gap
    end
    cairo_set_line_cap(cr, CAIRO_LINE_CAP_BUTT)
end

local function geometry(W, H)
    local R = math.min(W, H) / 2 - 8
    return W / 2, H / 2, R, R * .905
end

---------------------------------------------------------------- case
local function draw_case(cr, cx, cy, R, rd)
    local s = stops(cairo_pattern_create_radial(cx + 3, cy + 5, R * .9, cx + 3, cy + 5, R + 7),
        {{0, 0, 0, 0, .45}, {1, 0, 0, 0, 0}})
    cairo_set_source(cr, s); circle(cr, cx, cy, R + 7); cairo_fill(cr); cairo_pattern_destroy(s)

    -- polished brass, shaded around the ring
    local LIGHT = 5 * math.pi / 4                      -- light from the top-left
    conic_ring(cr, cx, cy, R * .94, R, LIGHT)

    cairo_save(cr)
    circle(cr, cx, cy, R); cairo_clip(cr)
    -- rounded profile: dark at both edges of the band, bright in the middle
    local prof = stops(cairo_pattern_create_radial(cx, cy, R * .94, cx, cy, R), {
        {0, .20, .12, .02, .55}, {.25, .20, .12, .02, 0}, {.55, 1, .98, .9, .22},
        {.80, 1, 1, 1, 0}, {1, .20, .12, .02, .60}})
    cairo_set_source(cr, prof); circle(cr, cx, cy, R); cairo_fill(cr); cairo_pattern_destroy(prof)
    -- very fine turning marks
    cairo_set_line_width(cr, .5)
    local r = rd
    while r < R do
        local v = math.random()
        if v > .5 then cairo_set_source_rgba(cr, 1, .97, .85, (v - .5) * .08)
        else cairo_set_source_rgba(cr, .3, .2, .05, v * .05) end
        circle(cr, cx, cy, r); cairo_stroke(cr)
        r = r + 1.2
    end
    -- light tarnish
    if BEZEL_WEAR > 0 then
        local W0 = WEATHER; WEATHER = BEZEL_WEAR
        blotches(cr, cx, cy, rd, R, 25, {.30, .20, .06}, .15, .35, R * .02, R * .07)
        specks(cr, cx, cy, R, 60, {.20, .13, .04}, .2, .5, .3, .9)
        WEATHER = W0
    end
    -- specular highlights
    cairo_set_line_cap(cr, CAIRO_LINE_CAP_ROUND)
    for k = 0, 3 do
        cairo_set_line_width(cr, R * (.035 - k * .008))
        cairo_set_source_rgba(cr, 1, .99, .93, .10 + k * .10)
        cairo_arc(cr, cx, cy, R * .965, math.rad(195 + k * 6), math.rad(255 - k * 6)); cairo_stroke(cr)
    end
    for k = 0, 2 do
        cairo_set_line_width(cr, R * (.025 - k * .007))
        cairo_set_source_rgba(cr, 1, .97, .88, .06 + k * .06)
        cairo_arc(cr, cx, cy, R * .965, math.rad(20 + k * 5), math.rad(55 - k * 5)); cairo_stroke(cr)
    end
    cairo_set_line_cap(cr, CAIRO_LINE_CAP_BUTT)
    -- mirror reflections: thin interrupted bright lines, plus a dark one
    local gw = math.max(1, R * .006)
    glints(cr, cx, cy, R * .972, LIGHT, gw, true)
    glints(cr, cx, cy, R * .958, LIGHT + .25, gw * .7, true)
    glints(cr, cx, cy, R * .988, LIGHT - .2, gw * .8, false)
    cairo_restore(cr)

    -- inner lip
    conic_ring(cr, cx, cy, R * .915, R * .945, math.pi / 4)   -- faces inward: lit from the opposite side
    cairo_set_source_rgba(cr, .15, .09, .02, .6); cairo_set_line_width(cr, 1)
    circle(cr, cx, cy, R * .945); cairo_stroke(cr)
    glints(cr, cx, cy, R * .932, math.pi / 4, math.max(1, R * .004), true)
    cairo_set_source_rgba(cr, .15, .10, .04, .9); circle(cr, cx, cy, R * .915); cairo_fill(cr)
end

---------------------------------------------------------------- dial
local function draw_dial(cr, cx, cy, rd)
    local d = stops(cairo_pattern_create_radial(cx - rd * .25, cy - rd * .3, rd * .05, cx, cy, rd * 1.05), {
        {0, DIAL_IN[1], DIAL_IN[2], DIAL_IN[3]}, {1, DIAL_OUT[1], DIAL_OUT[2], DIAL_OUT[3]}})
    cairo_set_source(cr, d); circle(cr, cx, cy, rd); cairo_fill(cr); cairo_pattern_destroy(d)

    cairo_save(cr); circle(cr, cx, cy, rd); cairo_clip(cr)
    -- silvering grain
    cairo_set_line_width(cr, .7)
    local r = 2
    while r < rd do
        local v = math.random()
        if v > .5 then cairo_set_source_rgba(cr, 1, 1, 1, (v - .5) * .10)
        else cairo_set_source_rgba(cr, 0, 0, 0, v * .06) end
        circle(cr, cx, cy, r); cairo_stroke(cr)
        r = r + 1.1
    end
    specks(cr, cx, cy, rd, 1500, {.25, .23, .20}, .04, .10, .3, .7)       -- matte texture
    -- uneven tarnish (silver goes grey-yellow-brown)
    blotches(cr, cx, cy, 0, rd, 22, {.45, .38, .25}, .05, .12, rd * .10, rd * .35)
    blotches(cr, cx, cy, 0, rd, 10, {.30, .30, .30}, .04, .09, rd * .08, rd * .25)
    -- darker toning toward the rim, where the bezel trapped moisture
    local v = stops(cairo_pattern_create_radial(cx, cy, rd * .55, cx, cy, rd), {
        {0, .35, .28, .16, 0}, {.8, .35, .28, .16, .10 * WEATHER}, {1, .28, .22, .12, .30 * WEATHER}})
    cairo_set_source(cr, v); circle(cr, cx, cy, rd); cairo_fill(cr); cairo_pattern_destroy(v)
    blotches(cr, cx, cy, rd * .85, rd, 25, {.30, .22, .10}, .08, .20, rd * .02, rd * .07)
    -- foxing and scratches
    specks(cr, cx, cy, rd, 90, {.35, .25, .12}, .08, .25, .5, 2.2)
    scratches(cr, cx, cy, rd, 35, rd * .25)
    cairo_restore(cr)
end

local function maker_line(cr, x, y, size)
    set_font(cr, size)
    local cs = chars(MAKER)
    local wm = tracked_width(cr, cs, size, TEXT_TRACK)
    local e = ext(cr, MAKER)
    local base = y - e.height / 2 - e.y_bearing
    set_font(cr, size * .6)
    local ws = ext(cr, MAKER_SUP).x_advance
    local px = x - (wm + ws) / 2
    set_font(cr, size)
    for _, c in ipairs(cs) do
        cairo_move_to(cr, px, base); cairo_show_text(cr, c)
        px = px + ext(cr, c).x_advance + TEXT_TRACK * size
    end
    set_font(cr, size * .6)
    cairo_move_to(cr, px - TEXT_TRACK * size * .5, base - size * .38); cairo_show_text(cr, MAKER_SUP)
end

local function draw_printing(cr, cx, cy, rd)
    rgb(cr, INK, .92)
    local w = rd * .004

    -- minute track
    local r0 = rd * .95
    cairo_set_line_width(cr, w); circle(cr, cx, cy, r0); cairo_stroke(cr)
    circle(cr, cx, cy, r0 - rd * MIN_TICK); cairo_stroke(cr)          -- inner ring
    ticks(cr, cx, cy, r0, 60, 5, rd * MIN_TICK, rd * MIN_TICK, w * .7, w * .7)
    for i = 0, 11 do
        cairo_save(cr); cairo_translate(cr, cx, cy); cairo_rotate(cr, i * PI2 / 12)
        cairo_move_to(cr, -rd * .016, -r0); cairo_line_to(cr, rd * .016, -r0)
        cairo_line_to(cr, 0, -r0 + rd * .040); cairo_close_path(cr); cairo_fill(cr)
        cairo_restore(cr)
    end

    -- Roman numerals
    rgb(cr, INK)
    for h = 1, 12 do
        roman(cr, ROMAN[h], cx, cy, rd * NUM_RADIUS, h / 12 * PI2, rd * NUM_HEIGHT)
    end
    rgb(cr, INK, .92)

    -- seconds dial
    local sx, sy, sr, k = sec_geom(cx, cy, rd)
    cairo_set_line_width(cr, w * .7)
    circle(cr, sx, sy, sr); cairo_stroke(cr)
    circle(cr, sx, sy, sr - rd * SEC_TICK * k); cairo_stroke(cr)
    for i = 0, 59 do
        local a = i / 60 * PI2
        local len, lw = rd * SEC_TICK * k, w * .5                   -- every second
        if i % 10 == 5 then len, lw = rd * SEC_TICK5 * k, w * .9    -- 5, 15, 25 ... (long)
        elseif i % 10 == 0 then lw = w * 1.2 end                    -- 10, 20 ... (numbered)
        local s_, c_ = math.sin(a), -math.cos(a)
        cairo_set_line_width(cr, lw)
        cairo_move_to(cr, sx + sr * s_, sy + sr * c_)
        cairo_line_to(cr, sx + (sr - len) * s_, sy + (sr - len) * c_)
        cairo_stroke(cr)
    end
    for s = 10, 60, 10 do
        local a = s / 60 * PI2
        local rr = sr - rd * k * (SEC_TICK + SEC_NUM_SIZE * .7)
        cairo_save(cr)                                              -- oriented like the ticks
        cairo_translate(cr, sx, sy); cairo_rotate(cr, a)
        text_tracked(cr, tostring(s), 0, -rr, rd * SEC_NUM_SIZE * k, -.04, .80, 1.10)
        cairo_restore(cr)
    end

    -- signature
    rgb(cr, INK, .85)
    maker_line(cr, cx, cy + rd * .21, rd * .056)
    text_tracked(cr, CITY, cx, cy + rd * .31, rd * .040, TEXT_TRACK * 1.5)

    -- worn ink: tiny flecks of dial colour over everything printed
    cairo_save(cr); circle(cr, cx, cy, rd); cairo_clip(cr)
    specks(cr, cx, cy, rd, 700, DIAL_IN, .25, .55, .3, .9)
    cairo_restore(cr)
end

local function build_static(W, H)
    local surf = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, W, H)
    local cr = cairo_create(surf)
    cairo_set_antialias(cr, CAIRO_ANTIALIAS_BEST)
    math.randomseed(1789)
    local cx, cy, R, rd = geometry(W, H)
    draw_case(cr, cx, cy, R, rd)
    draw_dial(cr, cx, cy, rd)
    draw_printing(cr, cx, cy, rd)
    cairo_destroy(cr)
    return surf
end

---------------------------------------------------------------- hands
local function cap(cr, x, y, r)
    local g = stops(cairo_pattern_create_radial(x - r * .3, y - r * .3, 0, x, y, r),
        {{0, .36, .44, .70}, {1, .04, .05, .16}})
    cairo_set_source(cr, g); circle(cr, x, y, r); cairo_fill(cr)
    cairo_pattern_destroy(g)
end

-- Breguet hand.  L length, w shaft half-width at the pivot, rpos moon position (0..1),
-- rr moon radius, tail = counterweight distance (nil = none), sh shadow offset.
-- The moon's hole is eccentric, shifted toward the tip: thin rim at the top,
-- heavy crescent at the bottom, as on genuine "pomme" hands.
local function breguet(cr, cx, cy, ang, L, w, rpos, rr, tail, sh)
    local rc = L * rpos
    cairo_save(cr)
    cairo_translate(cr, cx, cy); cairo_rotate(cr, ang)

    cairo_push_group(cr)
    cairo_set_source_rgba(cr, 1, 1, 1, 1)
    -- shaft, slightly concave taper up to the moon
    cairo_move_to(cr, -w, 0)
    cairo_curve_to(cr, -w * .6, -rc * .4, -w * .45, -rc * .7, -w * .38, -rc)
    cairo_line_to(cr, w * .38, -rc)
    cairo_curve_to(cr, w * .45, -rc * .7, w * .6, -rc * .4, w, 0)
    cairo_close_path(cr); cairo_fill(cr)
    if tail then
        cairo_move_to(cr, -w * .9, 0); cairo_line_to(cr, -w * .55, tail)
        cairo_line_to(cr, w * .55, tail); cairo_line_to(cr, w * .9, 0); cairo_close_path(cr); cairo_fill(cr)
        circle(cr, 0, tail, w * 2.0); cairo_fill(cr)
    end
    circle(cr, 0, -rc, rr); cairo_fill(cr)                               -- moon
    cairo_move_to(cr, -w * .55, -rc - rr * .85)                          -- lance tip
    cairo_curve_to(cr, -w * .45, -rc - rr * .85 - (L - rc - rr) * .5, -w * .1, -L * .99, 0, -L)
    cairo_curve_to(cr, w * .1, -L * .99, w * .45, -rc - rr * .85 - (L - rc - rr) * .5, w * .55, -rc - rr * .85)
    cairo_close_path(cr); cairo_fill(cr)
    circle(cr, 0, 0, w * 2.4); cairo_fill(cr)                            -- boss
    cairo_set_operator(cr, CAIRO_OPERATOR_CLEAR)
    circle(cr, 0, -rc - rr * .17, rr * .64); cairo_fill(cr)              -- eccentric hole
    if tail then circle(cr, 0, tail, w * 1.0); cairo_fill(cr) end
    cairo_set_operator(cr, CAIRO_OPERATOR_OVER)
    local mask = cairo_pop_group(cr)

    cairo_save(cr)
    cairo_rotate(cr, -ang); cairo_translate(cr, sh, sh * 1.4); cairo_rotate(cr, ang)
    cairo_set_source_rgba(cr, 0, 0, 0, .30); cairo_mask(cr, mask)
    cairo_restore(cr)

    local g = stops(cairo_pattern_create_linear(-rr, 0, rr, 0), {
        {0, .03, .04, .13}, {.42, .12, .18, .42}, {.50, .24, .33, .62},
        {.58, .09, .14, .36}, {1, .03, .04, .12}})
    cairo_set_source(cr, g); cairo_mask(cr, mask)
    cairo_pattern_destroy(g); cairo_pattern_destroy(mask)
    cairo_restore(cr)
end

local function glass(cr, cx, cy, rd)
    local s = stops(cairo_pattern_create_radial(cx, cy, rd * .92, cx, cy, rd),
        {{0, 0, 0, 0, 0}, {1, 0, 0, 0, .35}})
    cairo_set_source(cr, s); circle(cr, cx, cy, rd); cairo_fill(cr); cairo_pattern_destroy(s)
    if GLASS <= 0 then return end
    cairo_save(cr); circle(cr, cx, cy, rd); cairo_clip(cr)
    local g = stops(cairo_pattern_create_linear(cx - rd, cy - rd, cx, cy),
        {{0, 1, 1, 1, GLASS}, {1, 1, 1, 1, 0}})
    cairo_set_source(cr, g)
    cairo_save(cr); cairo_translate(cr, cx - rd * .25, cy - rd * .35); cairo_scale(cr, 1, .75)
    circle(cr, 0, 0, rd * .85); cairo_restore(cr)
    cairo_fill(cr); cairo_pattern_destroy(g)
    cairo_restore(cr)
end

---------------------------------------------------------------- main
function conky_draw_clock()
    if conky_window == nil then return end
    local W, H = conky_window.width, conky_window.height
    if W < 50 or H < 50 then return end

    if not STATIC or STATIC_W ~= W or STATIC_H ~= H then
        if STATIC then cairo_surface_destroy(STATIC) end
        STATIC, STATIC_W, STATIC_H = build_static(W, H), W, H
    end

    local cs = cairo_xlib_surface_create(conky_window.display, conky_window.drawable,
                                         conky_window.visual, W, H)
    local cr = cairo_create(cs)
    cairo_set_antialias(cr, CAIRO_ANTIALIAS_BEST)

    cairo_set_source_surface(cr, STATIC, 0, 0); cairo_paint(cr)

    local cx, cy, R, rd = geometry(W, H)
    local t = os.date("*t")
    local sx, sy, sr, k = sec_geom(cx, cy, rd)
    local hw = k * SEC_HAND_WIDTH

    breguet(cr, sx, sy, t.sec / 60 * PI2, sr * SEC_LEN, rd * .005 * hw, .72, rd * .018 * hw, sr * .28, rd * .006)
    cap(cr, sx, sy, rd * .012 * hw)
    breguet(cr, cx, cy, ((t.hour % 12) + t.min / 60) / 12 * PI2, rd * HOUR_LEN, rd * .012, .80, rd * .044, nil, rd * .012)
    breguet(cr, cx, cy, (t.min + t.sec / 60) / 60 * PI2, rd * MIN_LEN, rd * .010, .88, rd * .036, nil, rd * .014)
    cap(cr, cx, cy, rd * .026)

    glass(cr, cx, cy, rd)

    cairo_destroy(cr)
    cairo_surface_destroy(cs)
end
