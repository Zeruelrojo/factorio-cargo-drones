# Pruebas del fork

## Unitarias (sin Factorio)
```
lua5.2 tests/channel_test.lua .
```
Prueban la lógica del canal señal + valor (`mooring_helper`) con amarras simuladas.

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

Contra la versión original 1.18.3 el resultado es 3/6 (fallan los dos de aislamiento de canal y el del
insertador trabado, con 216 s trabado), lo que confirma que las pruebas detectan los problemas.

No se puede probar la ventana (GUI) en headless: no hay jugadores.
