-- Prueba del canal del dron (drone_channel) con drones simulados
-- Uso: lua5.2 tests/drone_channel_test.lua .
local fork = arg[1] or "."
defines = { wire_connector_id = { circuit_red = 1, circuit_green = 2 } }
package.path = fork .. "/cargo-drone/scripts/?.lua;" .. package.path

-- entity_property simulado: propiedades en una tabla por unit_number
local props = {}
package.loaded["entity_property"] = {
  is_managed = function(n) return props[n] ~= nil end,
  set_entity_property = function(e, k, v) props[e.unit_number][k] = v end,
  get_entity_property = function(e, k) return props[e.unit_number][k] end,
}
package.loaded["target_helper"] = {}
local dch = require("drone_channel")

local next_unit = 0
local function new_drone(managed)
  next_unit = next_unit + 1
  if managed ~= false then props[next_unit] = {} end
  return { valid = true, unit_number = next_unit }
end
local function eq(a, b, msg) if a ~= b then error(msg .. ": " .. tostring(a) .. " ~= " .. tostring(b)) end end

local A = { type = "virtual", name = "signal-A", quality = "normal" }
local B = { type = "virtual", name = "signal-B", quality = "normal" }
local A3 = "virtual/signal-A/normal=3"
local B3 = "virtual/signal-B/normal=3"

-- Dron sin canal: atiende todo, como siempre
local free = new_drone()
eq(dch.get_key(free), "", "dron nuevo sin canal")
eq(dch.serves(free, ""), true, "sin canal atiende sin canal")
eq(dch.serves(free, A3), true, "sin canal atiende A3")

-- Dron con canal: sólo su canal exacto
local a = new_drone()
eq(dch.set(a, A, 3), true, "fijar canal")
eq(dch.get_key(a), A3, "llave A3")
eq(dch.serves(a, A3), true, "A3 atiende A3")
eq(dch.serves(a, B3), false, "A3 no atiende B3")
eq(dch.serves(a, "virtual/signal-A/normal=4"), false, "A3 no atiende A4")
eq(dch.serves(a, ""), false, "A3 no atiende sin canal")

-- Valores: negativos y decimales se redondean hacia abajo, como en las amarras
dch.set(a, A, -7.6)
eq(dch.get_value(a), -8, "valor negativo redondeado")
eq(dch.describe(a), "[virtual-signal=signal-A] -8", "descripcion")

-- Señal sin type (item) y quitar el canal
dch.set(a, { name = "iron-plate" }, 1)
eq(dch.get_key(a), "item/iron-plate/normal=1", "item sin type")
dch.set(a, nil, 5)
eq(dch.get_key(a), "", "quitar señal = sin canal")
eq(dch.get_value(a), 0, "sin canal, valor 0")

-- Lista de drones libres: ¿alguno atiende el canal?
local b = new_drone(); dch.set(b, B, 3)
eq(dch.any_serves({ b }, B3), true, "B3 en la lista")
eq(dch.any_serves({ b }, A3), false, "nadie atiende A3")
eq(dch.any_serves({ b, free }, A3), true, "el dron sin canal atiende A3")
eq(dch.any_serves({}, A3), false, "lista vacía")
eq(dch.any_serves(nil, A3), true, "sin lista no se filtra")
local gone = new_drone(); dch.set(gone, A, 3); gone.valid = false
eq(dch.any_serves({ gone, b }, A3), false, "drones inválidos no cuentan")

-- Dron que el mod no administra: no se puede fijar y se trata como sin canal
local foreign = new_drone(false)
eq(dch.set(foreign, A, 3), false, "dron ajeno")
eq(dch.get_key(foreign), "", "dron ajeno sin canal")

-- Ruta del icono del botón compacto (1.21.1)
eq(dch.sprite_path(A), "virtual-signal/signal-A", "icono señal virtual")
eq(dch.sprite_path({ type = "item", name = "iron-plate" }), "item/iron-plate", "icono item")
eq(dch.sprite_path({ name = "iron-plate" }), "item/iron-plate", "icono item sin type")
eq(dch.sprite_path({ type = "fluid", name = "water" }), "fluid/water", "icono fluido")
eq(dch.sprite_path({ type = "space-location", name = "nauvis" }), "space-location/nauvis", "icono planeta")
eq(dch.sprite_path(nil), nil, "sin canal sin icono")
eq(dch.sprite_path({ type = "desconocido", name = "x" }), nil, "tipo desconocido sin icono")

print("canal del dron: todas las pruebas pasan")
