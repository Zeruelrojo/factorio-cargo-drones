# Pruebas del fork

## Unitarias (sin Factorio)
```
lua5.2 tests/channel_test.lua .
```
```
lua5.2 tests/drone_channel_test.lua .
```
Prueban la lógica del canal señal + valor de las amarras (`mooring_helper`) y del dron (`drone_channel`) con objetos simulados.

## Integración (Factorio headless real)
```
tests/run_integration.sh                       # prueba la carpeta cargo-drone de este repo
tests/run_integration.sh /ruta/a/cargo-drone   # prueba otra copia del mod (p. ej. la original)
```
Requiere Docker. Usa la imagen `factoriotools/factorio:2.1.26` (servidor headless oficial), crea una partida
con el mod y el mod de pruebas `cargo-drone-integration-test`, y corre 15 000 ticks en modo `--benchmark`.
Cada escenario vive en su propia superficie, con amarras, cofres, insertadores y drones reales:

| Escenario | Qué comprueba |
|-----------|---------------|
| `sin_canal` | Sin canal en ninguna amarra se entrega como siempre |
| `canal_igual` | Proveedor A 3 y solicitante A 3: se entrega |
| `canal_otro_valor` | Proveedor A 3 y solicitante A 4: no se entrega |
| `canal_aislado` | Proveedor A 3 con solicitantes A 3 y B 3: sólo recibe A 3 |
| `canal_por_circuito` | El valor del canal llega por circuito (A=3) aunque el escrito sea 9 |
| `insertador_trabado` | Insertadores desfasados cargando hierro y luego cobre: ninguno se queda trabado |
| `dron_canal_igual` | Amarras A 3 y dron A 3: se entrega |
| `dron_canal_distinto` | Amarras A 3 y el único dron en A 4: no se entrega |
| `dron_canal_ignora_sin_canal` | Amarras sin canal y el único dron en A 3: no se entrega |
| `dron_sin_canal_atiende` | Amarras B 3 y dron sin canal: se entrega, como siempre |
| `dron_reparto_por_canal` | Parejas A 3 y B 3 con un dron por canal: ambas reciben |
| `dron_no_bloquea` | Parejas A 3 y B 3 con un solo dron en B 3: B 3 recibe y A 3 no frena la cola |
| `dron_icono_canal` | Drones con canal de ítem, señal virtual y fluido dan un icono válido para el botón compacto; sin canal no hay icono (1.21.1) |

El canal del dron se fija desde la prueba con la interfaz remota `cargo-drone-channels`.

Contra la 1.20.1 (sin canal por dron) el resultado es 7/12: los cinco escenarios que fijan canal en el dron no
encuentran la interfaz. Con el filtro del dron anulado quedan 9/12, y sin el salto de pedidos sin dron quedan 11/12
(`dron_no_bloquea` queda en A3=0 B3=0), lo que confirma que las pruebas detectan cada parte.
En la 1.21.1, si el icono de una señal virtual usa un prefijo equivocado, falla `dron_icono_canal` (12/13).

Contra la versión original 1.18.3 el resultado es 3/6 (fallan los dos de aislamiento de canal y el del
insertador trabado, con 216 s trabado), lo que confirma que las pruebas detectan los problemas.

No se puede probar la ventana (GUI) en headless: no hay jugadores.
