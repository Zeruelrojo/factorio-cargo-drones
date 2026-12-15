-- Prueba de canales señal + valor (mooring_helper) con objetos simulados
local fork = arg[1] or "."
defines = { wire_connector_id = { circuit_red = 1, circuit_green = 2 } }
package.path = fork .. "/cargo-drone/scripts/?.lua;" .. package.path
package.loaded["entity_property"] = {}
package.loaded["target_helper"] = {}
package.loaded["filter_helper"] = nil
local mh = require("mooring_helper")

local function new_section() return { filters = {}, active = true, group = "" } end
local function new_mooring(n, circuit_value)
  local cb = { sections = {} }
  for i = 1, n do cb.sections[i] = new_section() end
  cb.sections_count = n
  function cb.get_section(i) return cb.sections[i] end
  function cb.add_section() cb.sections_count = cb.sections_count + 1; cb.sections[cb.sections_count] = new_section() end
  return {
    get_control_behavior = function() return cb end,
    get_signal = function(_, sig) return circuit_value or 0 end,
  }
end
local function eq(a, b, msg) if a ~= b then error(msg .. ": " .. tostring(a) .. " ~= " .. tostring(b)) end end

local A = { type = "virtual", name = "signal-A", quality = "normal" }
local B = { type = "virtual", name = "signal-B", quality = "normal" }

local old = new_mooring(9)              -- amarra de una versión anterior
eq(mh.get_channel_key(old), "", "sin canal en amarra vieja")
eq(old.get_control_behavior().sections_count, 9, "leer no agrega secciones")

local p = new_mooring(10); mh.set_channel(p, A, 3)
local r = new_mooring(9);  mh.set_channel(r, A, 3)
eq(r.get_control_behavior().sections_count, 10, "configurar agrega la sección 10")
eq(r.get_control_behavior().get_section(10).active, false, "sección de canal inactiva")
eq(mh.channels_match(mh.get_channel_key(p), mh.get_channel_key(r)), true, "A3 = A3")

local r2 = new_mooring(10); mh.set_channel(r2, A, 4)
eq(mh.channels_match(mh.get_channel_key(p), mh.get_channel_key(r2)), false, "A3 != A4")
local r3 = new_mooring(10); mh.set_channel(r3, B, 3)
eq(mh.channels_match(mh.get_channel_key(p), mh.get_channel_key(r3)), false, "A3 != B3")
eq(mh.channels_match(mh.get_channel_key(p), ""), false, "A3 != sin canal")
eq(mh.channels_match("", nil), true, "sin canal = sin canal")
local neg = new_mooring(10); mh.set_channel(neg, A, -7)
eq(mh.get_channel_value(neg), -7, "valor negativo")
eq(mh.get_channel_value_setting(neg), -7, "valor guardado")

mh.set_channel(p, nil, 0)
eq(mh.get_channel_key(p), "", "quitar señal = sin canal")

local c = new_mooring(10, 42); mh.set_channel(c, A, 1)
c.get_control_behavior().get_section(1).filters = {}
eq(mh.is_channel_circuit(c), false, "circuito apagado")
mh.set_channel_circuit(c, true)
eq(mh.is_channel_circuit(c), true, "circuito encendido")
eq(mh.get_channel_value(c), 42, "valor por circuito")
eq(mh.is_channel_value_from_circuit(c), true, "circuito manda")
local c0 = new_mooring(10, 0); mh.set_channel(c0, A, 5)
c0.get_control_behavior().get_section(1).filters = {}
mh.set_channel_circuit(c0, true)
eq(mh.get_channel_value(c0), 5, "circuito sin señal usa el valor escrito")
eq(mh.is_channel_value_from_circuit(c0), false, "circuito sin señal no manda")
eq(mh.describe_channel(A, 3), "[virtual-signal=signal-A] 3", "descripcion")
eq(mh.make_channel_key({ name = "iron-plate" }, 1), mh.make_channel_key({ type = "item", name = "iron-plate", quality = "normal" }, 1), "item sin type")
print("canal señal+valor: todas las pruebas pasan")
