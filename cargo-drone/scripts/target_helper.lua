
local name_list = require("name_list")
local ccse      = require("cc_string_encoder")
local ps        = require("player_storage")
local ep        = require("entity_property")
local fh        = require("filter_helper")

local signal_id_drone_limit     = { type = "virtual", name = "signal-L", quality = "normal" }
local signal_id_priority        = { type = "virtual", name = "signal-P", quality = "normal" }
local signal_id_drone_count     = { type = "virtual", name = "signal-C", quality = "normal" }
-- Señal de entrada para fijar los canales logísticos por circuito (máscara de bits)
local signal_id_channel         = { type = "virtual", name = "signal-N", quality = "normal" }

-- Canal por defecto: todo lo existente vive en el canal 1, así el comportamiento previo no cambia
local default_channel_mask      = 1

local section_index = {
    settings                        = 1,
    drone_limit                     = 2,
    priority_circuit                = 3,
    drone_count                     = 4,
    name_icons                      = 5,
    name                            = 6,
}

local setting_names = {
    drone_limit                     = "drone_limit",
    drone_limit_circuit             = "drone_limit_circuit",
    drone_limit_circuit_signal_id   = "drone_limit_circuit_signal_id",
    priority                        = "priority",
    priority_circuit                = "priority_circuit",
    priority_circuit_signal_id      = "priority_circuit_signal_id",
    drone_count_circuit             = "drone_count_circuit",
    drone_count_signal_id           = "drone_count_signal_id",
    channel_mask                    = "channel_mask",
    channel_circuit                 = "channel_circuit",
}
local settings_filters = {
    [setting_names.drone_limit]                     = "signal-A",
    [setting_names.drone_limit_circuit]             = "signal-B",
    [setting_names.drone_limit_circuit_signal_id]   = "signal-C",
    [setting_names.priority]                        = "signal-D",
    [setting_names.priority_circuit]                = "signal-E",
    [setting_names.priority_circuit_signal_id]      = "signal-F",
    [setting_names.drone_count_circuit]             = "signal-G",
    [setting_names.drone_count_signal_id]           = "signal-H",
    -- signal-K y signal-N no los usa mooring_helper (I, J, L, M, O) ni target_helper (A-H)
    [setting_names.channel_mask]                    = "signal-K",
    [setting_names.channel_circuit]                 = "signal-N",
}

local function get_settings_section(target)
    local cb = target.get_control_behavior()

    return cb.get_section(section_index.settings)
end

local function set_settings_value(target, setting_name, value)
    fh.set_filter_value(get_settings_section(target), settings_filters[setting_name], value)
end
local function get_settings_value(target, setting_name)
    return fh.get_filter_value(get_settings_section(target), settings_filters[setting_name])
end

local function set_signal_id(target, index, signal_id, value)
    local section = target.get_control_behavior().get_section(index)

    fh.set_signal_id_value(section, signal_id, value)
end

local function get_name_from_section(target)
    local cb = target.get_control_behavior()

    local section = cb.get_section(section_index.name)

    return ccse.decode(section)
end
local function get_name(target)
    return ep.get_entity_property(target, "target_name") or ""
end
local function set_name(target, name)
    local cb = target.get_control_behavior()

    local section_name = cb.get_section(section_index.name)
    local section_icons = cb.get_section(section_index.name_icons)

    name = ccse.encode(name, section_name, section_icons)

    ep.set_entity_property(target, "target_name", name)

    local name_render_object = ep.get_entity_property(target, "name_render_object")

    if name_render_object then
        name_render_object.text = name
    end
end
local function reload_name(target)
    ep.set_entity_property(target, "target_name", get_name_from_section(target))
end

local function update_name(target)
    local cb = target.get_control_behavior()

    local section_name = cb.get_section(section_index.name)
    local section_icons = cb.get_section(section_index.name_icons)

    local name = ccse.decode(section_name)

    if name == "" then
        name = name_list[math.random(#name_list)]
    end

    name = ccse.replace_icons(cb.get_section(section_index.name_icons), name)

    name = ccse.encode(name, section_name, section_icons)

    ep.set_entity_property(target, "target_name", name)

    local name_render_object = ep.get_entity_property(target, "name_render_object")

    if name_render_object then
        name_render_object.text = name
    end
end

local function set_drone_limit(target, limit)
    set_settings_value(target, setting_names.drone_limit, limit)
end
local function get_drone_limit(target)
    local limit = get_settings_value(target, setting_names.drone_limit)

    if limit == nil then
        return nil
    end

    if limit < 0 then
        limit = 0
    end

    return limit
end

local function get_drone_limit_circuit(target)
    return get_settings_value(target, setting_names.drone_limit_circuit) ~= nil
end
local function set_drone_limit_circuit(target, flag)
    if flag then
        set_settings_value(target, setting_names.drone_limit_circuit, 0)
    else
        set_settings_value(target, setting_names.drone_limit_circuit, nil)
    end
end

local function get_drone_limit_circuit_signal_id(target)
    if get_settings_value(target, setting_names.drone_limit_circuit_signal_id) == nil then
        return signal_id_drone_limit
    end

    local section = target.get_control_behavior().get_section(section_index.drone_limit)

    return section.get_slot(1).value
end
local function set_drone_limit_circuit_signal_id(target, signal_id)
    set_settings_value(target, setting_names.drone_limit_circuit_signal_id, 0)
    set_signal_id(target, section_index.drone_limit, signal_id, 0)
end

local function get_priority(target)
    local priority = get_settings_value(target, setting_names.priority) or 50

    if priority < 0 then
        priority = 0
    elseif priority > 255 then
        priority = 255
    end

    return priority
end
local function set_priority(target, limit)
    set_settings_value(target, setting_names.priority, limit)
end

local function get_priority_circuit(target)
    return get_settings_value(target, setting_names.priority_circuit) ~= nil
end
local function set_priority_circuit(target, flag)
    if flag then
        set_settings_value(target, setting_names.priority_circuit, 0)
    else
        set_settings_value(target, setting_names.priority_circuit, nil)
    end
end

local function get_priority_circuit_signal_id(target)
    if get_settings_value(target, setting_names.priority_circuit_signal_id) == nil then
        return signal_id_priority
    end

    local section = target.get_control_behavior().get_section(section_index.priority_circuit)

    return section.get_slot(1).value
end
local function set_priority_circuit_signal_id(target, signal_id)
    set_settings_value(target, setting_names.priority_circuit_signal_id, 0)
    set_signal_id(target, section_index.priority_circuit, signal_id, 0)
end

local function get_drone_count(target)
    return ep.get_entity_property(target, "drone_count") or 0
end
local function set_drone_count(target, count)
    if count <= 0 then
        count = nil
    end

    ep.set_entity_property(target, "drone_count", count)
end

local function get_drone_count_circuit(target)
    return get_settings_value(target, setting_names.drone_count_circuit) ~= nil
end
local function set_drone_count_circuit(target, flag)
    if flag then
        set_settings_value(target, setting_names.drone_count_circuit, 0)
    else
        set_settings_value(target, setting_names.drone_count_circuit, nil)
    end
end

local function get_drone_count_output(target)
    if not get_drone_count_circuit(target) then
        return 0
    end

    return get_drone_count(target)
end

local function get_drone_count_circuit_signal_id(target)
    if get_settings_value(target, setting_names.drone_count_signal_id) == nil then
        return signal_id_drone_count
    end

    local section = target.get_control_behavior().get_section(section_index.drone_count)

    return section.get_slot(1).value
end
local function set_drone_count_circuit_signal_id(target, signal_id)
    set_settings_value(target, setting_names.drone_count_signal_id, 0)
    set_signal_id(target, section_index.drone_count, signal_id, get_drone_count_output(target))
end

local function update_drone_count_output(target)
    local cb = target.get_control_behavior()

    local section = cb.get_section(section_index.drone_count)

    local signal_id = get_drone_count_circuit_signal_id(target)

    if not signal_id then
        return
    end

    local count = get_drone_count_output(target)

    section.filters = {
        {
            value = signal_id,
            min = count
        }
    }
end

local function clean_sections(control_behavior)
    for i = 1, 6 do
        local section = control_behavior.get_section(i)

        section.active = false
        section.group = ""
    end

    control_behavior.get_section(section_index.drone_count).active = true
end
local function clear_all_outputs(target)
    local cb = target.get_control_behavior()

    local section = cb.get_section(section_index.drone_count)

    local signal_filter = section.filters[1]

    if not signal_filter or not signal_filter.value then
        return
    end

    section.filters = {
        {
            value = signal_filter.value,
            min = 0
        }
    }
end
local function clean_settings(target)
    local cb = target.get_control_behavior()

    clean_sections(cb)

    clear_all_outputs(target)

    update_drone_count_output(target)
    update_name(target)
end

local target_helper = {}

function target_helper.create_name_render_object(target)
    local show_map_overlays = ps.get_show_map_overlays()

    local orientation = -31 / 360

    local lt = target.selection_box.left_top
    local rb = target.selection_box.right_bottom

    local offset_x = math.cos(orientation * math.pi) * (rb.x - lt.x + 2) / 2
    local offset_y = math.sin(orientation * math.pi) * (rb.y - lt.y + 2) / 2

    local name_render_object = rendering.draw_text{
        text = get_name(target),
        target = { entity = target, offset = { offset_x, offset_y } },
        surface = target.surface,
        render_mode = "chart",
        color = { 1, 1, 1 },
        scale_with_zoom = true,
        scale = 1.25,
        orientation = orientation,
        vertical_alignment = "middle",
        use_rich_text = true,
        visible = next(show_map_overlays) ~= nil,
        players = show_map_overlays,
    }

    ep.set_entity_property(target, "name_render_object", name_render_object)
end
function target_helper.update_name_render_object_visibility(target)
    local name_render_object = ep.get_entity_property(target, "name_render_object")

    if name_render_object then
        local show_map_overlays = ps.get_show_map_overlays()

        name_render_object.visible = next(show_map_overlays) ~= nil
        name_render_object.players = show_map_overlays
    end
end
function target_helper.clean_settings(target)
    clean_settings(target)
end
function target_helper.clear_all_outputs(target)
    clear_all_outputs(target)
end

function target_helper.get_name(target)
    return get_name(target)
end
function target_helper.set_name(target, name)
    set_name(target, name)
end
function target_helper.reload_name(target)
    reload_name(target)
end

function target_helper.is_drone_limit_enabled(target)
    return get_drone_limit(target) ~= nil
end
function target_helper.set_drone_limit_enabled(target, flag)
    if flag then
        set_drone_limit(target, 0)
    else
        set_drone_limit(target, nil)
    end
end

function target_helper.get_drone_limit_value(target)
    return get_drone_limit(target) or 0
end
function target_helper.set_drone_limit_value(target, value)
    set_drone_limit(target, value)
end

function target_helper.is_drone_limit_circuit(target)
    return get_drone_limit_circuit(target)
end
function target_helper.set_drone_limit_circuit(target, flag)
    if flag then
        set_drone_limit(target, 0)
        set_drone_limit_circuit(target, true)
    else
        set_drone_limit_circuit(target, false)
    end
end

function target_helper.get_drone_limit_circuit_signal_id(target)
    return get_drone_limit_circuit_signal_id(target)
end
function target_helper.set_drone_limit_circuit_signal_id(target, signal_id)
    set_drone_limit_circuit_signal_id(target, signal_id)
end

function target_helper.get_drone_limit(target)
    if not get_drone_limit_circuit(target) then
        return get_drone_limit(target)
    end

    local signal_id = get_drone_limit_circuit_signal_id(target)

    if signal_id == nil then
        return 0
    end

    local limit_signal = target.get_signal(signal_id, defines.wire_connector_id.circuit_red, defines.wire_connector_id.circuit_green)

    if limit_signal < 0 then
        return 0
    end

    return limit_signal
end

function target_helper.get_priority_value(target)
    return get_priority(target)
end
function target_helper.set_priority_value(target, value)
    if value < 0 then
        value = 0
    elseif value > 255 then
        value = 255
    end

    set_priority(target, value)
end

function target_helper.is_priority_circuit(target)
    return get_priority_circuit(target)
end
function target_helper.set_priority_circuit(target, flag)
    if flag then
        set_priority(target, nil)
        set_priority_circuit(target, true)
    else
        set_priority_circuit(target, false)
    end
end

function target_helper.get_priority_circuit_signal_id(target)
    return get_priority_circuit_signal_id(target)
end
function target_helper.set_priority_circuit_signal_id(target, signal_id)
    set_priority_circuit_signal_id(target, signal_id)
end

function target_helper.get_priority(target)
    if not get_priority_circuit(target) then
        return get_priority(target)
    end

    local signal_id = get_priority_circuit_signal_id(target)

    if signal_id == nil then
        return 0
    end

    local priority = target.get_signal(signal_id, defines.wire_connector_id.circuit_red, defines.wire_connector_id.circuit_green)

    if priority < 0 then
        return 0
    end

    if priority >= 256 then
        return 255
    end

    return priority
end

function target_helper.get_drone_count(target)
    return get_drone_count(target)
end
function target_helper.set_drone_count(target, value)
    if value < 0 then
        value = 0
    end

    set_drone_count(target, value)

    update_drone_count_output(target)
end

function target_helper.is_drone_count_circuit(target)
    return get_drone_count_circuit(target)
end
function target_helper.set_drone_count_circuit(target, flag)
    set_drone_count_circuit(target, flag)

    update_drone_count_output(target)
end

function target_helper.get_drone_count_circuit_signal_id(target)
    return get_drone_count_circuit_signal_id(target)
end
function target_helper.set_drone_count_circuit_signal_id(target, signal_id)
    set_drone_count_circuit_signal_id(target, signal_id)
end

function target_helper.is_at_drone_limit(target)
    local drone_limit = target_helper.get_drone_limit(target)

    if drone_limit == nil then
        return false
    end

    local target_count = get_drone_count(target)

    return target_count >= drone_limit
end

---------- Canales logísticos ----------
-- Un canal es un bit de una máscara de 32 bits (como las redes de LTN).
-- Un proveedor y un solicitante sólo se emparejan si comparten al menos un bit.
-- Una máscara 0 o ausente se interpreta como el canal por defecto (1).

local function normalize_channel_mask(mask)
    if mask == nil or mask == 0 then
        return default_channel_mask
    end

    return mask
end

function target_helper.get_channel_signal_id()
    return signal_id_channel
end

function target_helper.get_channel_mask_value(target)
    return normalize_channel_mask(get_settings_value(target, setting_names.channel_mask))
end
function target_helper.set_channel_mask_value(target, mask)
    if mask == nil or mask == default_channel_mask then
        set_settings_value(target, setting_names.channel_mask, nil)
    else
        set_settings_value(target, setting_names.channel_mask, mask)
    end
end

function target_helper.is_channel_circuit(target)
    return get_settings_value(target, setting_names.channel_circuit) ~= nil
end
function target_helper.set_channel_circuit(target, flag)
    if flag then
        set_settings_value(target, setting_names.channel_circuit, 0)
    else
        set_settings_value(target, setting_names.channel_circuit, nil)
    end
end

function target_helper.get_channel_mask(target)
    if not target_helper.is_channel_circuit(target) then
        return target_helper.get_channel_mask_value(target)
    end

    local mask = target.get_signal(signal_id_channel, defines.wire_connector_id.circuit_red, defines.wire_connector_id.circuit_green)

    return normalize_channel_mask(mask)
end

function target_helper.channels_match(mask_a, mask_b)
    return bit32.band(normalize_channel_mask(mask_a), normalize_channel_mask(mask_b)) ~= 0
end

-- Texto legible "1, 3, 5" para la interfaz
function target_helper.describe_channel_mask(mask)
    mask = normalize_channel_mask(mask)

    if bit32.band(mask, 0xFFFFFFFF) == 0xFFFFFFFF then
        return "*"
    end

    local channels = {}

    for bit = 0, 31 do
        if bit32.btest(mask, bit32.lshift(1, bit)) then
            table.insert(channels, tostring(bit + 1))
        end
    end

    return table.concat(channels, ", ")
end

-- Convierte "1, 3, 5-7" o "*" en una máscara. Devuelve nil si el texto no es válido.
function target_helper.parse_channel_list(text)
    if text == nil then
        return nil
    end

    text = text:gsub("%s", "")

    if text == "" then
        return nil
    end

    if text == "*" then
        return -1
    end

    local mask = 0

    for part in text:gmatch("[^,]+") do
        local first, last = part:match("^(%d+)%-(%d+)$")

        if first == nil then
            first = part:match("^(%d+)$")
            last = first
        end

        first = tonumber(first)
        last = tonumber(last)

        if first == nil or last == nil or first < 1 or last > 32 or first > last then
            return nil
        end

        for channel = first, last do
            mask = bit32.bor(mask, bit32.lshift(1, channel - 1))
        end
    end

    if mask == 0 then
        return nil
    end

    -- Los valores de circuito son enteros de 32 bits con signo
    if mask >= 0x80000000 then
        mask = mask - 0x100000000
    end

    return mask
end

return target_helper
