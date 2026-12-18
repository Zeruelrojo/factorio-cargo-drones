-- Pruebas de integración headless del fork de Cargo Drone (zeruelrojo).
-- Se ejecutan con:  factorio --benchmark partida.zip --benchmark-ticks N
-- Cada escenario vive en su propia superficie para que los drones no se mezclen.
-- Resultados en stdout con el prefijo CDTEST.

local SETUP_TICK = 10
local CHECK_TICK = 60 * 60 * 4   -- 4 minutos de juego

local SIGNAL_A = { type = "virtual", name = "signal-A", quality = "normal" }
local SIGNAL_B = { type = "virtual", name = "signal-B", quality = "normal" }

local function out(...)
    print("CDTEST " .. table.concat({ ... }, " "))
end

local function new_surface(name)
    local surface = game.create_surface(name, {
        width = 160,
        height = 160,
        default_enable_all_autoplace_controls = false,
        autoplace_settings = {
            entity = { treat_missing_as_default = false, settings = {} },
            decorative = { treat_missing_as_default = false, settings = {} },
            tile = { treat_missing_as_default = false, settings = { ["grass-1"] = {} } },
        },
        cliff_settings = { cliff_elevation_0 = 1024, cliff_elevation_interval = 10, richness = 0 },
        peaceful_mode = true,
    })

    surface.request_to_generate_chunks({ 0, 0 }, 3)
    surface.force_generate_chunk_requests()
    surface.always_day = true

    return surface
end

local function build(surface, name, position, extra)
    local params = { name = name, position = position, force = "player", raise_built = true }

    for k, v in pairs(extra or {}) do
        params[k] = v
    end

    local entity = surface.create_entity(params)

    if not entity then
        error("No se pudo crear " .. name .. " en " .. serpent.line(position))
    end

    return entity
end

local function wire(a, b)
    a.get_wire_connector(defines.wire_connector_id.circuit_red, true)
        .connect_to(b.get_wire_connector(defines.wire_connector_id.circuit_red, true), false)
end

-- Escribe el canal (señal + valor) en la sección 10 del combinador de la amarra,
-- el mismo formato que guarda la ventana del mod.
local function set_channel(mooring, signal_id, value, section_index)
    local cb = mooring.get_control_behavior()
    local index = section_index or 10

    while cb.sections_count < index do
        cb.add_section()
    end

    local section = cb.get_section(index)

    section.active = false
    section.filters = { { value = signal_id, min = value } }
end

local function signals_combinator(surface, position, mooring, items)
    local cc = build(surface, "constant-combinator", position)
    local section = cc.get_control_behavior().get_section(1)
    local filters = {}

    for name, count in pairs(items) do
        table.insert(filters, { value = { type = "item", name = name, quality = "normal" }, min = count })
    end

    section.filters = filters
    wire(cc, mooring)

    return cc
end

local function fuel(entity, count)
    entity.get_fuel_inventory().insert({ name = "coal", count = count or 10 })
end

-- Amarra con un cofre a la izquierda y un insertador (de quemado) que entra o sale de ella.
-- load = true: cofre -> amarra (proveedor). load = false: amarra -> cofre (solicitante).
local function power(surface, x, y)
    local eei = build(surface, "electric-energy-interface", { x, y })

    eei.power_production = 1000000000
    eei.electric_buffer_size = 1000000000

    build(surface, "substation", { x + 3, y })
end

local function mooring_with_chest(surface, kind, x, y, load, inserter_rows, inserter_names)
    local mooring = build(surface, "cargo-drone-mooring-constant-combinator-" .. kind, { x + 0.5, y + 0.5 })
    local chests, inserters = {}, {}

    for row, dy in ipairs(inserter_rows or { 0 }) do
        local chest = build(surface, "steel-chest", { x - 2.5, y + 0.5 + dy })
        local inserter

        local name = (inserter_names and inserter_names[row]) or "burner-inserter"

        if load then
            -- recoge del oeste (cofre) y suelta al este (amarra)
            inserter = build(surface, name, { x - 1.5, y + 0.5 + dy }, { direction = defines.direction.west })
        else
            -- recoge del este (amarra) y suelta al oeste (cofre)
            inserter = build(surface, name, { x - 1.5, y + 0.5 + dy }, { direction = defines.direction.east })
        end

        if name == "burner-inserter" then
            fuel(inserter, 20)
        end
        table.insert(chests, chest)
        table.insert(inserters, inserter)
    end

    return mooring, chests, inserters
end

local function drone(surface, x, y)
    local d = build(surface, "cargo-drone", { x, y })

    d.get_inventory(defines.inventory.fuel).insert({ name = "coal", count = 50 })

    return d
end

local function chest_count(chests, item)
    local total = 0

    for _, chest in ipairs(chests) do
        total = total + chest.get_inventory(defines.inventory.chest).get_item_count(item)
    end

    return total
end

-- Canal propio del dron (afinidad de ruta), por la interfaz pública del mod
local function set_drone_channel(d, signal_id, value)
    local ok = remote.call("cargo-drone-channels", "set_drone_channel", d, signal_id, value)

    if not ok then
        error("set_drone_channel no aceptó el dron")
    end
end

-- Pareja proveedor -> solicitante de hierro, opcionalmente en un canal
local function delivery_pair(s, y, signal_id, value)
    local p, pc = mooring_with_chest(s, "provider", -20, y, true)
    pc[1].insert({ name = "iron-plate", count = 200 })
    signals_combinator(s, { -19.5, y - 2.5 }, p, { ["iron-plate"] = 200 })

    local r, rc = mooring_with_chest(s, "requester", 20, y, false)
    signals_combinator(s, { 20.5, y - 2.5 }, r, { ["iron-plate"] = 20 })

    if signal_id then
        set_channel(p, signal_id, value)
        set_channel(r, signal_id, value)
    end

    return rc
end

---------- Escenarios ----------

local scenarios = {}

-- Canal igual (A 3 / A 3): debe entregar
scenarios.canal_igual = {
    setup = function(s)
        local p, pc = mooring_with_chest(s, "provider", -20, 0, true)
        pc[1].insert({ name = "iron-plate", count = 200 })
        signals_combinator(s, { -19.5, -2.5 }, p, { ["iron-plate"] = 200 })
        set_channel(p, SIGNAL_A, 3)

        local r, rc = mooring_with_chest(s, "requester", 20, 0, false)
        signals_combinator(s, { 20.5, -2.5 }, r, { ["iron-plate"] = 20 })
        set_channel(r, SIGNAL_A, 3)

        drone(s, 0, 10)

        return { req = rc }
    end,
    check = function(ctx)
        local got = chest_count(ctx.req, "iron-plate")

        return got > 0, "entregado=" .. got
    end,
}

-- Mismo símbolo, otro valor (A 3 / A 4): no debe entregar
scenarios.canal_otro_valor = {
    setup = function(s)
        local p, pc = mooring_with_chest(s, "provider", -20, 0, true)
        pc[1].insert({ name = "iron-plate", count = 200 })
        signals_combinator(s, { -19.5, -2.5 }, p, { ["iron-plate"] = 200 })
        set_channel(p, SIGNAL_A, 3)

        local r, rc = mooring_with_chest(s, "requester", 20, 0, false)
        signals_combinator(s, { 20.5, -2.5 }, r, { ["iron-plate"] = 20 })
        set_channel(r, SIGNAL_A, 4)

        drone(s, 0, 10)

        return { req = rc }
    end,
    check = function(ctx)
        local got = chest_count(ctx.req, "iron-plate")

        return got == 0, "entregado=" .. got
    end,
}

-- Un proveedor A 3 y dos solicitantes: A 3 recibe, B 3 no
scenarios.canal_aislado = {
    setup = function(s)
        local p, pc = mooring_with_chest(s, "provider", -20, 0, true)
        pc[1].insert({ name = "iron-plate", count = 400 })
        signals_combinator(s, { -19.5, -2.5 }, p, { ["iron-plate"] = 400 })
        set_channel(p, SIGNAL_A, 3)

        local r1, rc1 = mooring_with_chest(s, "requester", 20, -15, false)
        signals_combinator(s, { 20.5, -17.5 }, r1, { ["iron-plate"] = 20 })
        set_channel(r1, SIGNAL_A, 3)

        local r2, rc2 = mooring_with_chest(s, "requester", 20, 15, false)
        signals_combinator(s, { 20.5, 12.5 }, r2, { ["iron-plate"] = 20 })
        set_channel(r2, SIGNAL_B, 3)

        drone(s, 0, 10)
        drone(s, 0, -10)

        return { r1 = rc1, r2 = rc2 }
    end,
    check = function(ctx)
        local a = chest_count(ctx.r1, "iron-plate")
        local b = chest_count(ctx.r2, "iron-plate")

        return a > 0 and b == 0, "A3=" .. a .. " B3=" .. b
    end,
}

-- Valor del canal por circuito: el proveedor tiene A con valor escrito 9, pero el circuito manda A=3
scenarios.canal_por_circuito = {
    setup = function(s)
        local p, pc = mooring_with_chest(s, "provider", -20, 0, true)
        pc[1].insert({ name = "iron-plate", count = 200 })
        local cc = signals_combinator(s, { -19.5, -2.5 }, p, { ["iron-plate"] = 200 })
        local section = cc.get_control_behavior().get_section(1)
        local filters = section.filters

        table.insert(filters, { value = SIGNAL_A, min = 3 })
        section.filters = filters
        set_channel(p, SIGNAL_A, 9)

        -- Bandera "valor del canal por circuito" (sección 1, signal-Q), como la guarda la ventana
        local settings = p.get_control_behavior().get_section(1)
        local sf = settings.filters

        table.insert(sf, { value = { type = "virtual", name = "signal-Q", quality = "normal" }, min = 0 })
        settings.filters = sf

        local r, rc = mooring_with_chest(s, "requester", 20, 0, false)
        signals_combinator(s, { 20.5, -2.5 }, r, { ["iron-plate"] = 20 })
        set_channel(r, SIGNAL_A, 3)

        drone(s, 0, 10)

        return { req = rc }
    end,
    check = function(ctx)
        local got = chest_count(ctx.req, "iron-plate")

        return got > 0, "entregado=" .. got
    end,
}

-- Sin canal en ninguna: debe seguir funcionando como siempre
scenarios.sin_canal = {
    setup = function(s)
        local p, pc = mooring_with_chest(s, "provider", -20, 0, true)
        pc[1].insert({ name = "iron-plate", count = 200 })
        signals_combinator(s, { -19.5, -2.5 }, p, { ["iron-plate"] = 200 })

        local r, rc = mooring_with_chest(s, "requester", 20, 0, false)
        signals_combinator(s, { 20.5, -2.5 }, r, { ["iron-plate"] = 20 })

        drone(s, 0, 10)

        return { req = rc }
    end,
    check = function(ctx)
        local got = chest_count(ctx.req, "iron-plate")

        return got > 0, "entregado=" .. got
    end,
}

-- Insertador trabado: 3 insertadores (en masa, rápido y normal; los normales con mano de 3) cargan
-- de cofres; se piden 7 de hierro y luego 7 de cobre.
-- Sin la corrección, un insertador se queda con hierro en la mano y no puede soltarlo en el dron de cobre.
scenarios.insertador_trabado = {
    setup = function(s)
        -- Insertadores en masa con bonos de mano investigados, como en una partida avanzada
        game.forces.player.bulk_inserter_capacity_bonus = 10
        game.forces.player.inserter_stack_size_bonus = 2
        power(s, -26, 0)

        -- Tres tipos de insertador con velocidades distintas: quedan desfasados como en una fábrica real
        local p, pc, pins = mooring_with_chest(s, "provider", -20, 0, true, { -1, 0, 1 }, { "bulk-inserter", "fast-inserter", "inserter" })

        for _, chest in ipairs(pc) do
            chest.insert({ name = "iron-plate", count = 100 })
            chest.insert({ name = "copper-plate", count = 100 })
        end
        signals_combinator(s, { -19.5, -2.5 }, p, { ["iron-plate"] = 300, ["copper-plate"] = 300 })

        -- Fase 1: sólo se pide hierro. Fase 2 (cuando llega el hierro): se deja de pedir hierro y se pide cobre.
        local ri, rci = mooring_with_chest(s, "requester", 20, -15, false)
        local iron_cc = signals_combinator(s, { 20.5, -17.5 }, ri, { ["iron-plate"] = 15 })

        local rcu, rccu = mooring_with_chest(s, "requester", 20, 15, false)
        local copper_cc = signals_combinator(s, { 20.5, 12.5 }, rcu, {})

        drone(s, 0, 10)

        return {
            provider_inserters = pins, provider_chests = pc, iron = rci, copper = rccu, stuck_seen = 0,
            iron_cc = iron_cc, copper_cc = copper_cc, phase = 1,
        }
    end,
    -- Se revisa cada segundo: un insertador del proveedor con algo en la mano y el ítem que el
    -- dron acoplado no acepta durante más de 10 s cuenta como trabado.
    monitor = function(ctx, s)
        ctx.held_for = ctx.held_for or {}

        if ctx.phase == 1 and chest_count(ctx.iron, "iron-plate") >= 15 then
            ctx.phase = 2
            ctx.iron_cc.get_control_behavior().get_section(1).filters = {}
            ctx.copper_cc.get_control_behavior().get_section(1).filters = {
                { value = { type = "item", name = "copper-plate", quality = "normal" }, min = 7 },
            }
        end

        for i, inserter in ipairs(ctx.provider_inserters) do
            local held = inserter.held_stack

            if held.valid_for_read and inserter.drop_target and inserter.drop_target.proxy_target_entity == nil then
                ctx.held_for[i] = (ctx.held_for[i] or 0) + 1
            elseif held.valid_for_read then
                local target = inserter.drop_target and inserter.drop_target.proxy_target_entity
                local inv = target and target.get_inventory(inserter.drop_target.proxy_target_inventory)

                if inv and not inv.can_insert(held) then
                    ctx.held_for[i] = (ctx.held_for[i] or 0) + 1
                else
                    ctx.held_for[i] = 0
                end
            else
                ctx.held_for[i] = 0
            end

            if ctx.held_for[i] > 10 then
                ctx.stuck_seen = ctx.stuck_seen + 1
            end
        end
    end,
    check = function(ctx)
        local iron = chest_count(ctx.iron, "iron-plate")
        local copper = chest_count(ctx.copper, "copper-plate")
        local ok = iron >= 15 and copper >= 7 and ctx.stuck_seen == 0

        return ok, "hierro=" .. iron .. " cobre=" .. copper .. " segundos_trabado=" .. ctx.stuck_seen
    end,
}

-- Insertador con mano de 3 (bono de pila 2) y un dron ACOPLADO que pide 50 postes (una pila exacta)
-- y hierro del mismo cofre. 50 no es múltiplo de 3: el último giro sólo cabe en parte. Cubre que el
-- insertador nunca quede con postes que el dron ya no acepta (reporte del Señor del 2026-12-18).
-- Pasa también sin la 1.23.2: en Factorio 2.1 el insertador sólo toma lo que cabe en el dron.
scenarios.insertador_pila_3 = {
    setup = function(s)
        game.forces.player.inserter_stack_size_bonus = 2
        power(s, -26, 0)

        local p, pc, pins = mooring_with_chest(s, "provider", -20, 0, true, { 0 }, { "inserter" })

        pc[1].insert({ name = "small-electric-pole", count = 100 })
        pc[1].insert({ name = "iron-plate", count = 100 })
        signals_combinator(s, { -19.5, -2.5 }, p, { ["small-electric-pole"] = 100, ["iron-plate"] = 100 })

        local r, rc = mooring_with_chest(s, "requester", 20, 0, false)

        signals_combinator(s, { 20.5, -2.5 }, r, { ["small-electric-pole"] = 50, ["iron-plate"] = 30 })
        drone(s, 0, 10)

        return { inserter = pins[1], req = rc, stuck_seen = 0, max_hand = 0 }
    end,
    monitor = function(ctx, s)
        local inserter = ctx.inserter
        local held = inserter.held_stack

        if held.valid_for_read then
            ctx.max_hand = math.max(ctx.max_hand, held.count)
        end

        local target = inserter.drop_target and inserter.drop_target.proxy_target_entity
        local inv = target and target.get_inventory(inserter.drop_target.proxy_target_inventory)

        if held.valid_for_read and inv and not inv.can_insert(held) then
            ctx.held_for = (ctx.held_for or 0) + 1
        else
            ctx.held_for = 0
        end

        if ctx.held_for > 10 then
            ctx.stuck_seen = ctx.stuck_seen + 1
        end
    end,
    check = function(ctx)
        local poles = chest_count(ctx.req, "small-electric-pole")
        local iron = chest_count(ctx.req, "iron-plate")
        local ok = poles >= 50 and iron >= 30 and ctx.stuck_seen == 0

        return ok, "postes=" .. poles .. " hierro=" .. iron .. " mano_max=" .. ctx.max_hand .. " segundos_trabado=" .. ctx.stuck_seen
    end,
}

-- Mismo arreglo del insertador, pero con el cofre de origen SIEMPRE lleno (como un "mall": otro
-- insertador lo rellena) y mano de 3. Cubre que lo que quede en la mano al desacoplar no se quede
-- atorado frente al siguiente dron, que viene por hierro (reporte del Señor del 2026-12-18).
-- Pasa también sin la 1.23.2: no se logró que el cofre lleno rechazara la devolución.
scenarios.insertador_cofre_lleno = {
    setup = function(s)
        game.forces.player.inserter_stack_size_bonus = 2
        power(s, -26, 0)

        local p, pc, pins = mooring_with_chest(s, "provider", -20, 0, true, { -1, 0, 1 }, { "inserter", "fast-inserter", "inserter" })

        for i, chest in ipairs(pc) do
            local inv = chest.get_inventory(defines.inventory.chest)

            for slot = 1, #inv do
                if slot <= #inv - 8 then
                    inv[slot].set_stack({ name = "small-electric-pole", count = 50 })
                else
                    inv[slot].set_stack({ name = "iron-plate", count = 100 })
                end
            end

            -- Rellenador: cofre infinito de postes -> insertador -> cofre del proveedor
            local infinity = build(s, "infinity-chest", { -24.5, 0.5 + (i - 2) })

            infinity.set_infinity_container_filter(1, { name = "small-electric-pole", quality = "normal", count = 50, mode = "at-least", index = 1 })
            build(s, "inserter", { -23.5, 0.5 + (i - 2) }, { direction = defines.direction.west })
        end

        signals_combinator(s, { -19.5, -2.5 }, p, { ["small-electric-pole"] = 3000, ["iron-plate"] = 2400 })

        local rp, rpc = mooring_with_chest(s, "requester", 20, -15, false)
        local poles_cc = signals_combinator(s, { 20.5, -17.5 }, rp, { ["small-electric-pole"] = 50 })

        local ri, ric = mooring_with_chest(s, "requester", 20, 15, false)
        local iron_cc = signals_combinator(s, { 20.5, 12.5 }, ri, {})

        drone(s, 0, 10)

        return {
            provider_inserters = pins, poles = rpc, iron = ric, poles_cc = poles_cc, iron_cc = iron_cc,
            phase = 1, stuck_seen = 0, held_without_drone = 0,
        }
    end,
    monitor = function(ctx, s)
        ctx.held_for = ctx.held_for or {}

        if ctx.phase == 1 and chest_count(ctx.poles, "small-electric-pole") >= 50 then
            ctx.phase = 2
            ctx.poles_cc.get_control_behavior().get_section(1).filters = {}
            ctx.iron_cc.get_control_behavior().get_section(1).filters = {
                { value = { type = "item", name = "iron-plate", quality = "normal" }, min = 30 },
            }
        end

        for i, inserter in ipairs(ctx.provider_inserters) do
            local held = inserter.held_stack
            local target = inserter.drop_target and inserter.drop_target.proxy_target_entity
            local inv = target and target.get_inventory(inserter.drop_target.proxy_target_inventory)

            if held.valid_for_read and inv and not inv.can_insert(held) then
                ctx.held_for[i] = (ctx.held_for[i] or 0) + 1
            else
                ctx.held_for[i] = 0
            end

            if ctx.held_for[i] > 10 then
                ctx.stuck_seen = ctx.stuck_seen + 1
            end

            if held.valid_for_read and not target then
                ctx.held_without_drone = ctx.held_without_drone + 1
            end
        end
    end,
    check = function(ctx)
        local poles = chest_count(ctx.poles, "small-electric-pole")
        local iron = chest_count(ctx.iron, "iron-plate")
        local ok = poles >= 50 and iron >= 30 and ctx.stuck_seen == 0

        return ok, "postes=" .. poles .. " hierro=" .. iron .. " segundos_trabado=" .. ctx.stuck_seen .. " mano_sin_dron=" .. ctx.held_without_drone
    end,
}

-- Igual que en la captura del Señor (2026-12-18): los insertadores (mano de 3) que cargan la amarra
-- no toman de un cofre sino de la SALIDA de una máquina ensambladora o de una banda. Lo que queda en
-- su mano al desacoplar no se puede devolver a un cofre, y si la ranura del dron que se va ya está
-- llena (postes, pila de 50) el insertador se queda trabado con postes frente al siguiente dron.

-- Ensambladora de postes alimentada por un cofre infinito; tres insertadores largos van a la amarra
local function poles_from_assembler(s)
    game.forces.player.recipes["small-electric-pole"].enabled = true

    local assembler = build(s, "assembling-machine-3", { -24.5, 0.5 })

    assembler.set_recipe("small-electric-pole")

    local infinity = build(s, "infinity-chest", { -27.5, 0.5 })

    infinity.set_infinity_container_filter(1, { name = "wood", quality = "normal", count = 50, mode = "at-least", index = 1 })
    infinity.set_infinity_container_filter(2, { name = "copper-cable", quality = "normal", count = 100, mode = "at-least", index = 2 })
    build(s, "inserter", { -26.5, 0.5 }, { direction = defines.direction.west })

    local inserters = {}

    for _, dy in ipairs({ -1, 0, 1 }) do
        table.insert(inserters, build(s, "long-handed-inserter", { -21.5, 0.5 + dy }, { direction = defines.direction.west }))
    end

    return inserters
end

-- Banda vertical llena de postes desde un cofre infinito; tres insertadores toman de ella
local function poles_from_belt(s)
    for y = -1.5, 1.5 do
        build(s, "transport-belt", { -22.5, y }, { direction = defines.direction.south })
    end

    local infinity = build(s, "infinity-chest", { -24.5, -1.5 })

    infinity.set_infinity_container_filter(1, { name = "small-electric-pole", quality = "normal", count = 50, mode = "at-least", index = 1 })
    build(s, "inserter", { -23.5, -1.5 }, { direction = defines.direction.west })

    local inserters = {}

    for _, dy in ipairs({ -1, 0, 1 }) do
        table.insert(inserters, build(s, "inserter", { -21.5, 0.5 + dy }, { direction = defines.direction.west }))
    end

    return inserters
end

local function stuck_hands_scenario(make_source)
    return {
        setup = function(s)
            game.forces.player.inserter_stack_size_bonus = 2
            power(s, -30, 6)

            local p = build(s, "cargo-drone-mooring-constant-combinator-provider", { -19.5, 0.5 })
            local inserters = make_source(s)

            -- Hierro de un cofre normal por el lado norte de la amarra
            local iron_chest = build(s, "steel-chest", { -19.5, -2.5 })

            iron_chest.insert({ name = "iron-plate", count = 200 })
            build(s, "inserter", { -19.5, -1.5 }, { direction = defines.direction.north })

            signals_combinator(s, { -16.5, -2.5 }, p, { ["small-electric-pole"] = 3000, ["iron-plate"] = 200 })

            local rp, rpc = mooring_with_chest(s, "requester", -5, -12, false)
            local poles_cc = signals_combinator(s, { -4.5, -14.5 }, rp, { ["small-electric-pole"] = 50 })

            local ri, ric = mooring_with_chest(s, "requester", -5, 12, false)
            local iron_cc = signals_combinator(s, { -4.5, 9.5 }, ri, {})

            drone(s, -10, 6)

            return {
                inserters = inserters, poles = rpc, iron = ric, poles_cc = poles_cc, iron_cc = iron_cc,
                phase = 1, stuck_seen = 0, max_hand = 0, held_for = {},
            }
        end,
        -- Fase 2 en cuanto llegan los primeros postes: el siguiente viaje del dron es por hierro
        monitor = function(ctx, s)
            if ctx.phase == 1 and chest_count(ctx.poles, "small-electric-pole") > 0 then
                ctx.phase = 2
                ctx.poles_cc.get_control_behavior().get_section(1).filters = {}
                ctx.iron_cc.get_control_behavior().get_section(1).filters = {
                    { value = { type = "item", name = "iron-plate", quality = "normal" }, min = 30 },
                }
            end

            -- Trabado: con algo en la mano que el dron acoplado no acepta durante más de 10 s
            for i, inserter in ipairs(ctx.inserters) do
                local held = inserter.held_stack

                if held.valid_for_read then
                    ctx.max_hand = math.max(ctx.max_hand, held.count)
                end

                local target = inserter.drop_target and inserter.drop_target.proxy_target_entity
                local inv = target and target.get_inventory(inserter.drop_target.proxy_target_inventory)

                if held.valid_for_read and inv and not inv.can_insert(held) then
                    ctx.held_for[i] = (ctx.held_for[i] or 0) + 1
                else
                    ctx.held_for[i] = 0
                end

                if ctx.held_for[i] > 10 then
                    ctx.stuck_seen = ctx.stuck_seen + 1
                end
            end
        end,
        check = function(ctx)
            local poles = chest_count(ctx.poles, "small-electric-pole")
            local iron = chest_count(ctx.iron, "iron-plate")
            local ok = poles >= 50 and iron >= 30 and ctx.stuck_seen == 0

            return ok, "postes=" .. poles .. " hierro=" .. iron .. " mano_max=" .. ctx.max_hand .. " segundos_trabado=" .. ctx.stuck_seen
        end,
    }
end

scenarios.insertador_desde_ensambladora = stuck_hands_scenario(poles_from_assembler)
scenarios.insertador_desde_banda = stuck_hands_scenario(poles_from_belt)

-- Captura del Señor del 2026-12-18 con la 1.23.2: el dron sigue ACOPLADO esperando otros ítems,
-- su ranura de munición ya está llena (200) y el insertador sostiene más munición, así que nunca
-- toma lo que falta del cofre y el dron no se va. Se reproduce ese estado tal cual: cuando la
-- ranura de cable (pila de 200) del dron acoplado se llena, se le pone cable en la mano al
-- insertador y llega el hierro al cofre. Sin liberar la mano mientras el dron está acoplado, el
-- insertador nunca toma el hierro y el dron no se va.
scenarios.insertador_acoplado = {
    setup = function(s)
        game.forces.player.inserter_stack_size_bonus = 2
        power(s, -26, 0)

        local p, pc, pins = mooring_with_chest(s, "provider", -20, 0, true, { 0 }, { "fast-inserter" })

        -- El hierro aún no está en el cofre (aunque las señales lo anuncian): el dron llena el cable y
        -- se queda acoplado esperándolo, como en la captura.
        pc[1].insert({ name = "copper-cable", count = 600 })
        signals_combinator(s, { -19.5, -2.5 }, p, { ["copper-cable"] = 600, ["iron-plate"] = 100 })

        local r, rc = mooring_with_chest(s, "requester", -5, 10, false)

        signals_combinator(s, { -4.5, 7.5 }, r, { ["copper-cable"] = 200, ["iron-plate"] = 10 })
        drone(s, -10, 5)

        return { inserter = pins[1], chest = pc[1], req = rc, stuck_seen = 0, held_for = 0, injected = false }
    end,
    monitor = function(ctx, s)
        local inserter = ctx.inserter
        local target = inserter.drop_target and inserter.drop_target.proxy_target_entity
        local inv = target and target.get_inventory(inserter.drop_target.proxy_target_inventory)

        if not ctx.injected and inv and inv.get_item_count("copper-cable") >= 200 then
            -- Estado de la captura: ranura llena y el insertador con más del mismo ítem en la mano.
            -- Luego llega el hierro que falta al cofre.
            inserter.held_stack.set_stack({ name = "copper-cable", count = 2 })
            ctx.chest.insert({ name = "iron-plate", count = 100 })
            ctx.injected = true
        end

        local held = inserter.held_stack

        if held.valid_for_read and inv and not inv.can_insert(held) then
            ctx.held_for = ctx.held_for + 1
        else
            ctx.held_for = 0
        end

        if ctx.held_for > 10 then
            ctx.stuck_seen = ctx.stuck_seen + 1
        end
    end,
    check = function(ctx)
        local cable = chest_count(ctx.req, "copper-cable")
        local iron = chest_count(ctx.req, "iron-plate")
        local ok = ctx.injected and cable >= 200 and iron >= 10 and ctx.stuck_seen == 0

        return ok, "cable=" .. cable .. " hierro=" .. iron .. " puesto_en_mano=" .. tostring(ctx.injected) .. " segundos_trabado=" .. ctx.stuck_seen
    end,
}

-- Vía limpia (2026-12-18): un insertador rápido toma de un cofre y el dron se queda acoplado
-- esperando el cobre. Sin límite de mano, al final toma 3 cuando al dron sólo le caben 1 o 2 y el
-- resto se le queda en la mano (el respaldo de cada segundo lo regresaba por código: "aparece y
-- desaparece"). Con la mano de uno en uno cerca del lleno, nunca toma de más. Se revisa cada tick y
-- también que, ya ido el dron, el insertador recupere su tamaño de mano.
scenarios.insertador_no_toma_de_mas = {
    setup = function(s)
        game.forces.player.inserter_stack_size_bonus = 2
        power(s, -30, 6)

        local p = build(s, "cargo-drone-mooring-constant-combinator-provider", { -19.5, 0.5 })
        local chest = build(s, "steel-chest", { -22.5, -0.5 })

        chest.insert({ name = "firearm-magazine", count = 2000 })

        local inserter = build(s, "fast-inserter", { -21.5, -0.5 }, { direction = defines.direction.west })
        local copper_chest = build(s, "steel-chest", { -19.5, -2.5 })

        build(s, "inserter", { -19.5, -1.5 }, { direction = defines.direction.north })
        signals_combinator(s, { -15.5, -2.5 }, p, { ["firearm-magazine"] = 5000, ["copper-plate"] = 200 })

        local r, rc = mooring_with_chest(s, "requester", -5, 12, false)

        signals_combinator(s, { -4.5, 9.5 }, r, { ["firearm-magazine"] = 150, ["copper-plate"] = 10 })
        drone(s, -10, 6)

        return { inserter = inserter, copper = copper_chest, req = rc, episodes = 0, rejected = false, fed = false, docked_at = nil }
    end,
    every_tick = function(ctx, tick)
        local inserter = ctx.inserter
        local drop_target = inserter.drop_target
        local target = drop_target and drop_target.type == "proxy-container" and drop_target.proxy_target_entity
        local inv = target and target.get_inventory(drop_target.proxy_target_inventory)

        if inv and not ctx.docked_at then
            ctx.docked_at = tick
        end

        local held = inserter.held_stack
        local rejected = held.valid_for_read and inv ~= nil and not inv.can_insert(held)

        if rejected and not ctx.rejected then
            ctx.episodes = ctx.episodes + 1
        end

        ctx.rejected = rejected

        -- El cobre llega 60 s después de acoplar: mientras, el dron llena sus cargadores hasta el tope
        if ctx.docked_at and not ctx.fed and tick > ctx.docked_at + 3600 then
            ctx.copper.insert({ name = "copper-plate", count = 200 })
            ctx.fed = true
        end
    end,
    check = function(ctx)
        local ammo = chest_count(ctx.req, "firearm-magazine")
        local copper = chest_count(ctx.req, "copper-plate")
        local override = ctx.inserter.inserter_stack_size_override
        local ok = ammo >= 150 and copper >= 10 and ctx.episodes == 0 and override == 0

        return ok, "cargadores=" .. ammo .. " cobre=" .. copper .. " tomas_de_mas=" .. ctx.episodes .. " mano_restaurada=" .. tostring(override == 0)
    end,
}

-- Dron con el mismo canal que las amarras (A 3): entrega
scenarios.dron_canal_igual = {
    setup = function(s)
        local rc = delivery_pair(s, 0, SIGNAL_A, 3)
        local d = drone(s, 0, 10)

        set_drone_channel(d, SIGNAL_A, 3)

        return { req = rc }
    end,
    check = function(ctx)
        local got = chest_count(ctx.req, "iron-plate")

        return got > 0, "entregado=" .. got
    end,
}

-- Amarras en A 3 y el único dron en A 4: no entrega
scenarios.dron_canal_distinto = {
    setup = function(s)
        local rc = delivery_pair(s, 0, SIGNAL_A, 3)
        local d = drone(s, 0, 10)

        set_drone_channel(d, SIGNAL_A, 4)

        return { req = rc }
    end,
    check = function(ctx)
        local got = chest_count(ctx.req, "iron-plate")

        return got == 0, "entregado=" .. got
    end,
}

-- Amarras sin canal y el único dron en A 3: no entrega (el dron con canal sólo atiende su canal)
scenarios.dron_canal_ignora_sin_canal = {
    setup = function(s)
        local rc = delivery_pair(s, 0, nil)
        local d = drone(s, 0, 10)

        set_drone_channel(d, SIGNAL_A, 3)

        return { req = rc }
    end,
    check = function(ctx)
        local got = chest_count(ctx.req, "iron-plate")

        return got == 0, "entregado=" .. got
    end,
}

-- Dron sin canal con amarras en B 3: entrega, como siempre
scenarios.dron_sin_canal_atiende = {
    setup = function(s)
        local rc = delivery_pair(s, 0, SIGNAL_B, 3)

        drone(s, 0, 10)

        return { req = rc }
    end,
    check = function(ctx)
        local got = chest_count(ctx.req, "iron-plate")

        return got > 0, "entregado=" .. got
    end,
}

-- Dos parejas (A 3 y B 3) y un dron por canal: cada pareja la atiende su dron.
scenarios.dron_reparto_por_canal = {
    setup = function(s)
        local rca = delivery_pair(s, -15, SIGNAL_A, 3)
        local rcb = delivery_pair(s, 15, SIGNAL_B, 3)
        local da = drone(s, 0, -5)
        local db = drone(s, 0, 5)

        set_drone_channel(da, SIGNAL_A, 3)
        set_drone_channel(db, SIGNAL_B, 3)

        return { a = rca, b = rcb }
    end,
    check = function(ctx)
        local a = chest_count(ctx.a, "iron-plate")
        local b = chest_count(ctx.b, "iron-plate")

        return a > 0 and b > 0, "A3=" .. a .. " B3=" .. b
    end,
}

-- Un pedido en A 3 sin dron que lo atienda no debe bloquear al de B 3 (sólo hay un dron, en B 3)
scenarios.dron_no_bloquea = {
    setup = function(s)
        local rca = delivery_pair(s, -15, SIGNAL_A, 3)
        local rcb = delivery_pair(s, 15, SIGNAL_B, 3)
        local d = drone(s, 0, 0)

        set_drone_channel(d, SIGNAL_B, 3)

        return { a = rca, b = rcb }
    end,
    check = function(ctx)
        local a = chest_count(ctx.a, "iron-plate")
        local b = chest_count(ctx.b, "iron-plate")

        return a == 0 and b > 0, "A3=" .. a .. " B3=" .. b
    end,
}

---------- Canal en estaciones de recarga (1.22.0) ----------

-- Estación de recarga con un cofre de carbón que la alimenta; opcionalmente en un canal
local function refueler(s, x, y, signal_id, value)
    local m, chests = mooring_with_chest(s, "refueler", x, y, true)

    chests[1].insert({ name = "coal", count = 200 })

    if signal_id then
        set_channel(m, signal_id, value)
    end

    return chests, m
end

-- Dron con poco combustible (debajo del umbral de recarga), opcionalmente con canal
local function hungry_drone(s, x, y, signal_id, value)
    local d = build(s, "cargo-drone", { x, y })

    d.get_inventory(defines.inventory.fuel).insert({ name = "coal", count = 3 })

    if signal_id then
        set_drone_channel(d, signal_id, value)
    end

    return d
end

local function coal_taken(chests)
    return 200 - chest_count(chests, "coal")
end

local function drone_coal(d)
    if not d.valid then
        return -1
    end

    return d.get_inventory(defines.inventory.fuel).get_item_count("coal")
end

-- El margen de 2 cubre el carbón que un insertador deja en la mano esperando un dron.
local USED = 5
local UNTOUCHED = 2

-- Dron en A 3: recarga en la estación A 3 aunque esté lejos, no en la pública ni en la B 3 cercanas
scenarios.recarga_su_canal = {
    setup = function(s)
        local own = refueler(s, 35, 10, SIGNAL_A, 3)
        local public = refueler(s, 8, -8)
        local other = refueler(s, 8, 8, SIGNAL_B, 3)
        local d = hungry_drone(s, 0, 0, SIGNAL_A, 3)

        return { own = own, public = public, other = other, d = d }
    end,
    check = function(ctx)
        local own, public, other = coal_taken(ctx.own), coal_taken(ctx.public), coal_taken(ctx.other)
        local ok = own > USED and public <= UNTOUCHED and other <= UNTOUCHED

        return ok, "A3=" .. own .. " publica=" .. public .. " B3=" .. other .. " dron=" .. drone_coal(ctx.d)
    end,
}

-- Dron en A 3 sin ninguna estación A 3: usa la pública (lejos), nunca la B 3 (cerca)
scenarios.recarga_publica_sin_su_canal = {
    setup = function(s)
        local public = refueler(s, 35, 10)
        local other = refueler(s, 8, 8, SIGNAL_B, 3)
        local d = hungry_drone(s, 0, 0, SIGNAL_A, 3)

        return { public = public, other = other, d = d }
    end,
    check = function(ctx)
        local public, other = coal_taken(ctx.public), coal_taken(ctx.other)

        return public > USED and other <= UNTOUCHED, "publica=" .. public .. " B3=" .. other .. " dron=" .. drone_coal(ctx.d)
    end,
}

-- Dron sin canal: usa la estación pública (lejos), no la A 3 (cerca), que es de otra flota
scenarios.recarga_sin_canal_publica = {
    setup = function(s)
        local public = refueler(s, 35, 10)
        local other = refueler(s, 8, 8, SIGNAL_A, 3)
        local d = hungry_drone(s, 0, 0)

        return { public = public, other = other, d = d }
    end,
    check = function(ctx)
        local public, other = coal_taken(ctx.public), coal_taken(ctx.other)

        return public > USED and other <= UNTOUCHED, "publica=" .. public .. " A3=" .. other .. " dron=" .. drone_coal(ctx.d)
    end,
}

-- Dron sin canal y sólo una estación A 3: la usa, para no quedarse varado (como hoy)
scenarios.recarga_sin_canal_cualquiera = {
    setup = function(s)
        local only = refueler(s, 20, 0, SIGNAL_A, 3)
        local d = hungry_drone(s, 0, 0)

        return { only = only, d = d }
    end,
    check = function(ctx)
        local only = coal_taken(ctx.only)

        return only > USED, "A3=" .. only .. " dron=" .. drone_coal(ctx.d)
    end,
}

-- Dron en A 3 y sólo una estación B 3: no entra a la de otro canal (avisa al jugador)
scenarios.recarga_no_cruza_canal = {
    setup = function(s)
        local other = refueler(s, 10, 0, SIGNAL_B, 3)
        local d = hungry_drone(s, 0, 0, SIGNAL_A, 3)

        return { other = other, d = d }
    end,
    check = function(ctx)
        local other = coal_taken(ctx.other)
        local coal = drone_coal(ctx.d)

        return other <= UNTOUCHED and coal <= 3, "B3=" .. other .. " dron=" .. coal
    end,
}

---------- Canal en el depósito (1.23.0) ----------

-- Depósito, opcionalmente en un canal (sección 7 de su combinador)
local function depot(s, x, y, signal_id, value)
    local d = build(s, "cargo-drone-depot-constant-combinator", { x + 0.5, y + 0.5 })

    if signal_id then
        set_channel(d, signal_id, value, 7)
    end

    return d
end

-- Un dron estacionado queda entre 7 y 15 casillas de su depósito
local PARKED = 17

local function dist(a, b)
    local dx, dy = a.position.x - b.position.x, a.position.y - b.position.y

    return math.floor(math.sqrt(dx * dx + dy * dy))
end

local function parked_report(d, depots)
    local parts = {}

    for name, dep in pairs(depots) do
        table.insert(parts, name .. "=" .. dist(d, dep))
    end

    table.sort(parts)

    return table.concat(parts, " ")
end

-- Dron libre en A 3: se estaciona en el depósito A 3 lejano, no en el público ni en el B 3 cercanos
scenarios.deposito_su_canal = {
    setup = function(s)
        local own = depot(s, 50, 30, SIGNAL_A, 3)
        local public = depot(s, -20, 0)
        local other = depot(s, 20, 0, SIGNAL_B, 3)
        local d = drone(s, 0, 0)

        set_drone_channel(d, SIGNAL_A, 3)

        return { d = d, own = own, public = public, other = other }
    end,
    check = function(ctx)
        local report = parked_report(ctx.d, { A3 = ctx.own, publico = ctx.public, B3 = ctx.other })

        return dist(ctx.d, ctx.own) <= PARKED, report
    end,
}

-- Dron libre en A 3 sin depósito A 3: usa el público lejano, nunca el B 3 cercano
scenarios.deposito_publico_sin_su_canal = {
    setup = function(s)
        local public = depot(s, 50, 30)
        local other = depot(s, 20, 0, SIGNAL_B, 3)
        local d = drone(s, 0, 0)

        set_drone_channel(d, SIGNAL_A, 3)

        return { d = d, public = public, other = other }
    end,
    check = function(ctx)
        local report = parked_report(ctx.d, { publico = ctx.public, B3 = ctx.other })

        return dist(ctx.d, ctx.public) <= PARKED, report
    end,
}

-- Dron libre sin canal: usa el depósito público lejano, no el A 3 cercano
scenarios.deposito_sin_canal_publico = {
    setup = function(s)
        local public = depot(s, 50, 30)
        local other = depot(s, 20, 0, SIGNAL_A, 3)
        local d = drone(s, 0, 0)

        return { d = d, public = public, other = other }
    end,
    check = function(ctx)
        local report = parked_report(ctx.d, { publico = ctx.public, A3 = ctx.other })

        return dist(ctx.d, ctx.public) <= PARKED, report
    end,
}

-- Dron libre sin canal y sólo un depósito A 3: lo usa, como hoy
scenarios.deposito_sin_canal_cualquiera = {
    setup = function(s)
        local only = depot(s, 40, 0, SIGNAL_A, 3)
        local d = drone(s, 0, 0)

        return { d = d, only = only }
    end,
    check = function(ctx)
        return dist(ctx.d, ctx.only) <= PARKED, parked_report(ctx.d, { A3 = ctx.only })
    end,
}

-- Dron libre en A 3 y sólo un depósito B 3: no se estaciona en él, se queda donde está
scenarios.deposito_no_cruza_canal = {
    setup = function(s)
        local other = depot(s, 40, 0, SIGNAL_B, 3)
        local d = drone(s, 0, 0)

        set_drone_channel(d, SIGNAL_A, 3)

        return { d = d, other = other }
    end,
    check = function(ctx)
        local moved = math.floor(math.sqrt(ctx.d.position.x ^ 2 + ctx.d.position.y ^ 2))

        return dist(ctx.d, ctx.other) > PARKED and moved <= 2, parked_report(ctx.d, { B3 = ctx.other }) .. " movido=" .. moved
    end,
}

---------- Cambio de canal con drones ya estacionados o en camino (1.23.1) ----------

local SWITCH_TICK = 60 * 60   -- al minuto de juego, ya estacionado

local SIGNAL_C = { type = "virtual", name = "signal-C", quality = "normal" }

-- Dron A 3 estacionado en el depósito A 3; luego ese depósito pasa a C 7 y el otro a A 3:
-- se despega y se va al nuevo depósito A 3 (el error que vio Oswaldo en la 1.23.0)
scenarios.deposito_cambia_canal_deposito = {
    setup = function(s)
        local x = depot(s, 20, 0, SIGNAL_A, 3)
        local y = depot(s, -40, 30, SIGNAL_B, 3)
        local d = drone(s, 0, 0)

        set_drone_channel(d, SIGNAL_A, 3)

        return { d = d, x = x, y = y, phase = 1 }
    end,
    monitor = function(ctx)
        if ctx.phase == 1 and game.tick >= SWITCH_TICK then
            ctx.phase = 2
            ctx.before = dist(ctx.d, ctx.x)
            set_channel(ctx.x, SIGNAL_C, 7, 7)
            set_channel(ctx.y, SIGNAL_A, 3, 7)
        end
    end,
    check = function(ctx)
        local ok = (ctx.before or 99) <= PARKED and dist(ctx.d, ctx.y) <= PARKED

        return ok, "antes_X=" .. tostring(ctx.before) .. " " .. parked_report(ctx.d, { X = ctx.x, Y = ctx.y })
    end,
}

-- Dron A 3 estacionado en el depósito A 3; luego el dron pasa a B 3: se va al depósito B 3
scenarios.deposito_cambia_canal_dron = {
    setup = function(s)
        local x = depot(s, 20, 0, SIGNAL_A, 3)
        local y = depot(s, -40, 30, SIGNAL_B, 3)
        local d = drone(s, 0, 0)

        set_drone_channel(d, SIGNAL_A, 3)

        return { d = d, x = x, y = y, phase = 1 }
    end,
    monitor = function(ctx)
        if ctx.phase == 1 and game.tick >= SWITCH_TICK then
            ctx.phase = 2
            ctx.before = dist(ctx.d, ctx.x)
            set_drone_channel(ctx.d, SIGNAL_B, 3)
        end
    end,
    check = function(ctx)
        local ok = (ctx.before or 99) <= PARKED and dist(ctx.d, ctx.y) <= PARKED

        return ok, "antes_X=" .. tostring(ctx.before) .. " " .. parked_report(ctx.d, { X = ctx.x, Y = ctx.y })
    end,
}

-- Dron A 3 estacionado en el depósito A 3, que pasa a B 3: como ya no hay depósito A 3,
-- se va al público
scenarios.deposito_cambio_a_publico = {
    setup = function(s)
        local x = depot(s, 20, 0, SIGNAL_A, 3)
        local y = depot(s, -40, 30)
        local d = drone(s, 0, 0)

        set_drone_channel(d, SIGNAL_A, 3)

        return { d = d, x = x, y = y, phase = 1 }
    end,
    monitor = function(ctx)
        if ctx.phase == 1 and game.tick >= SWITCH_TICK then
            ctx.phase = 2
            ctx.before = dist(ctx.d, ctx.x)
            set_channel(ctx.x, SIGNAL_B, 3, 7)
        end
    end,
    check = function(ctx)
        local ok = (ctx.before or 99) <= PARKED and dist(ctx.d, ctx.y) <= PARKED

        return ok, "antes_X=" .. tostring(ctx.before) .. " " .. parked_report(ctx.d, { X = ctx.x, publico = ctx.y })
    end,
}

-- Dron A 3 estacionado en el único depósito, A 3, que pasa a B 3: queda libre (no sigue
-- asignado a un depósito de otro canal) y, cuando aparece un depósito A 3, se va a él
scenarios.deposito_cambio_sin_destino = {
    setup = function(s)
        local x = depot(s, 20, 0, SIGNAL_A, 3)
        local d = drone(s, 0, 0)

        set_drone_channel(d, SIGNAL_A, 3)

        return { d = d, x = x, phase = 1 }
    end,
    monitor = function(ctx, s)
        if ctx.phase == 1 and game.tick >= SWITCH_TICK then
            ctx.phase = 2
            ctx.before = dist(ctx.d, ctx.x)
            set_channel(ctx.x, SIGNAL_B, 3, 7)
        elseif ctx.phase == 2 and game.tick >= SWITCH_TICK * 2 then
            ctx.phase = 3
            ctx.y = depot(s, -40, 30, SIGNAL_A, 3)
        end
    end,
    check = function(ctx)
        local ok = (ctx.before or 99) <= PARKED and ctx.y ~= nil and dist(ctx.d, ctx.y) <= PARKED

        return ok, "antes_X=" .. tostring(ctx.before) .. " " .. parked_report(ctx.d, { X = ctx.x, Y = ctx.y or ctx.x })
    end,
}

-- Dron A 3 estacionado en un depósito A 3: si aparece otro depósito A 3 más cerca y vacío,
-- no se mueve (sólo cambia de depósito cuando el canal deja de coincidir)
scenarios.deposito_estacionado_se_queda = {
    setup = function(s)
        local x = depot(s, 30, 0, SIGNAL_A, 3)
        local d = drone(s, 0, 0)

        set_drone_channel(d, SIGNAL_A, 3)

        return { d = d, x = x, phase = 1 }
    end,
    monitor = function(ctx, s)
        if ctx.phase == 1 and game.tick >= SWITCH_TICK then
            ctx.phase = 2
            ctx.before = dist(ctx.d, ctx.x)
            ctx.y = depot(s, -10, 30, SIGNAL_A, 3)
        end
    end,
    check = function(ctx)
        local ok = (ctx.before or 99) <= PARKED and dist(ctx.d, ctx.x) <= PARKED

        return ok, "antes_X=" .. tostring(ctx.before) .. " " .. parked_report(ctx.d, { X = ctx.x, Y = ctx.y or ctx.x })
    end,
}

-- Dron A 3 en camino a recargar en la estación A 3; a medio camino esa estación pasa a B 5 y la
-- otra a A 3: cambia de rumbo y recarga en la nueva A 3
scenarios.recarga_cambia_canal = {
    setup = function(s)
        local x, xm = refueler(s, 60, 0, SIGNAL_A, 3)
        local y, ym = refueler(s, -60, 0, SIGNAL_B, 5)
        local d = hungry_drone(s, 0, 0, SIGNAL_A, 3)

        return { d = d, x = x, y = y, xm = xm, ym = ym, phase = 1 }
    end,
    monitor = function(ctx)
        if ctx.phase == 1 and ctx.d.valid and ctx.d.position.x > 4 then
            ctx.phase = 2
            ctx.switch_x = math.floor(ctx.d.position.x)

            set_channel(ctx.xm, SIGNAL_B, 5)
            set_channel(ctx.ym, SIGNAL_A, 3)
        end
    end,
    check = function(ctx)
        local x, y = coal_taken(ctx.x), coal_taken(ctx.y)
        local ok = ctx.switch_x ~= nil and y > USED and x <= UNTOUCHED

        return ok, "cambio_en_x=" .. tostring(ctx.switch_x) .. " X=" .. x .. " Y=" .. y .. " dron=" .. drone_coal(ctx.d)
    end,
}

local order = {
    "sin_canal", "canal_igual", "canal_otro_valor", "canal_aislado", "canal_por_circuito", "insertador_trabado", "insertador_pila_3", "insertador_cofre_lleno", "insertador_desde_ensambladora", "insertador_desde_banda", "insertador_acoplado", "insertador_no_toma_de_mas",
    "dron_canal_igual", "dron_canal_distinto", "dron_canal_ignora_sin_canal", "dron_sin_canal_atiende",
    "dron_reparto_por_canal", "dron_no_bloquea",
    "recarga_su_canal", "recarga_publica_sin_su_canal", "recarga_sin_canal_publica",
    "recarga_sin_canal_cualquiera", "recarga_no_cruza_canal",
    "deposito_su_canal", "deposito_publico_sin_su_canal", "deposito_sin_canal_publico",
    "deposito_sin_canal_cualquiera", "deposito_no_cruza_canal",
    "deposito_cambia_canal_deposito", "deposito_cambia_canal_dron", "deposito_cambio_a_publico",
    "deposito_cambio_sin_destino", "deposito_estacionado_se_queda", "recarga_cambia_canal",
}

script.on_event(defines.events.on_tick, function(event)
    if event.tick == SETUP_TICK then
        storage.ctx = {}
        out("INICIO cargo-drone", script.active_mods["cargo-drone"])

        for _, name in ipairs(order) do
            local ok, err = pcall(function()
                local s = new_surface("cdtest-" .. name)

                storage.ctx[name] = scenarios[name].setup(s)
                storage.ctx[name].surface = s
            end)

            if not ok then
                out("ERROR_SETUP", name, tostring(err))
            end
        end
    end

    if event.tick > SETUP_TICK and storage.ctx then
        for _, name in ipairs(order) do
            local ctx = storage.ctx[name]

            if ctx and scenarios[name].every_tick then
                scenarios[name].every_tick(ctx, event.tick)
            end
        end
    end

    if event.tick > SETUP_TICK and event.tick % 60 == 0 and storage.ctx then
        for _, name in ipairs(order) do
            local ctx = storage.ctx[name]

            if ctx and scenarios[name].monitor then
                scenarios[name].monitor(ctx, ctx.surface)
            end
        end
    end

    if event.tick == CHECK_TICK and storage.ctx then
        local passed, total = 0, 0

        for _, name in ipairs(order) do
            total = total + 1

            local ctx = storage.ctx[name]

            if not ctx then
                out("FALLA", name, "sin_setup")
            else
                local ok, result, detail = pcall(scenarios[name].check, ctx)

                if not ok then
                    out("FALLA", name, "error=" .. tostring(result))
                elseif result then
                    passed = passed + 1
                    out("PASA", name, detail)
                else
                    out("FALLA", name, detail)
                end
            end
        end

        out("RESUMEN", passed .. "/" .. total)
    end
end)
