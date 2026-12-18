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
| `insertador_pila_3` | Mano de 3 y un dron que pide una pila exacta de 50 postes: el insertador no se queda con postes |
| `insertador_cofre_lleno` | Cofre de origen siempre lleno (como un "mall"): nada se queda en la mano frente al siguiente dron |
| `insertador_desde_ensambladora` | Tres insertadores largos toman postes de la salida de una ensambladora; el siguiente viaje es por hierro y ninguno se queda trabado |
| `insertador_desde_banda` | Igual, pero los insertadores toman los postes de una banda |
| `insertador_acoplado` | Dron acoplado con la ranura de cable llena y el insertador con más cable en la mano: se libera y el dron recibe el hierro que esperaba |
| `insertador_no_toma_de_mas` | Insertador rápido toma de un cofre y el dron se queda acoplado esperando cobre: revisado cada tick, nunca toma más cargadores de los que caben y al irse el dron recupera su tamaño de mano |
| `dron_canal_igual` | Amarras A 3 y dron A 3: se entrega |
| `dron_canal_distinto` | Amarras A 3 y el único dron en A 4: no se entrega |
| `dron_canal_ignora_sin_canal` | Amarras sin canal y el único dron en A 3: no se entrega |
| `dron_sin_canal_atiende` | Amarras B 3 y dron sin canal: se entrega, como siempre |
| `dron_reparto_por_canal` | Parejas A 3 y B 3 con un dron por canal: ambas reciben |
| `dron_no_bloquea` | Parejas A 3 y B 3 con un solo dron en B 3: B 3 recibe y A 3 no frena la cola |
| `recarga_su_canal` | Dron A 3 con poco combustible: recarga en la estación A 3 lejana, no en la pública ni en la B 3 cercanas |
| `recarga_publica_sin_su_canal` | Dron A 3 sin estación A 3: recarga en la pública lejana, no en la B 3 cercana |
| `recarga_sin_canal_publica` | Dron sin canal: recarga en la pública lejana, no en la A 3 cercana |
| `recarga_sin_canal_cualquiera` | Dron sin canal y sólo una estación A 3: la usa, para no quedarse varado |
| `recarga_no_cruza_canal` | Dron A 3 y sólo una estación B 3: no entra en ella |
| `deposito_su_canal` | Dron libre en A 3: se estaciona en el depósito A 3 lejano, no en el público ni en el B 3 cercanos |
| `deposito_publico_sin_su_canal` | Dron libre en A 3 sin depósito A 3: usa el público lejano, no el B 3 cercano |
| `deposito_sin_canal_publico` | Dron libre sin canal: usa el depósito público lejano, no el A 3 cercano |
| `deposito_sin_canal_cualquiera` | Dron libre sin canal y sólo un depósito A 3: lo usa, como hoy |
| `deposito_no_cruza_canal` | Dron libre en A 3 y sólo un depósito B 3: se queda donde está |
| `deposito_cambia_canal_deposito` | Dron A 3 estacionado; su depósito pasa a C 7 y el otro a A 3: se va al nuevo A 3 |
| `deposito_cambia_canal_dron` | Dron A 3 estacionado que pasa a B 3: se va al depósito B 3 |
| `deposito_cambio_a_publico` | Dron A 3 estacionado; su depósito pasa a B 3: se va al público |
| `deposito_cambio_sin_destino` | Dron A 3 estacionado en el único depósito, que pasa a B 3: queda libre y va al A 3 que aparece después |
| `deposito_estacionado_se_queda` | Dron A 3 estacionado: no se mueve si aparece otro depósito A 3 más cerca |
| `recarga_cambia_canal` | Dron A 3 en camino a recargar; su estación pasa a B 5 y la otra a A 3: cambia de rumbo |

El canal del dron se fija desde la prueba con la interfaz remota `cargo-drone-channels`.

Contra la 1.20.1 (sin canal por dron) el resultado es 7/12: los cinco escenarios que fijan canal en el dron no
encuentran la interfaz. Con el filtro del dron anulado quedan 9/12, y sin el salto de pedidos sin dron quedan 11/12
(`dron_no_bloquea` queda en A3=0 B3=0), lo que confirma que las pruebas detectan cada parte.

Canal en estaciones de recarga (1.22.0): 17/17. Si el dron elige la estación sin mirar el canal (como antes),
quedan 13/17: fallan los cuatro escenarios que dependen del canal; `recarga_sin_canal_cualquiera` pasa en ambos casos
porque es el comportamiento de siempre. El aviso de "sin estación" no se puede comprobar: headless no tiene jugadores.

Canal en el depósito (1.23.0): 22/22. Si el depósito se elige sin mirar el canal (como antes), quedan 18/22:
fallan los cuatro escenarios que dependen del canal; `deposito_sin_canal_cualquiera` pasa en ambos casos.

Contra la versión original 1.18.3 el resultado es 3/6 (fallan los dos de aislamiento de canal y el del
insertador trabado, con 216 s trabado), lo que confirma que las pruebas detectan los problemas.

No se puede probar la ventana (GUI) en headless: no hay jugadores.

Con la 1.23.0 y las pruebas de la 1.23.1 quedan 23/28: fallan los cinco escenarios de cambio de canal
(el error que se reportó: los drones estacionados no se despegan). `deposito_estacionado_se_queda` pasa
en ambas versiones porque cuida que la corrección no haga mover drones sin necesidad.

Insertador que no toma de un cofre (1.23.2, reporte con mano de 3): 32/32. Con la 1.23.1 quedan 30/32:
fallan `insertador_desde_ensambladora` e `insertador_desde_banda`, porque lo que quedaba en la mano sólo se
podía devolver a un cofre. `insertador_pila_3` e `insertador_cofre_lleno` pasan en ambas versiones.

Mano con algo que el dron acoplado ya no acepta (1.23.3, segundo reporte con captura): 33/33. Con la 1.23.2
falla `insertador_acoplado` (192 s trabado, el dron no se va), porque sólo se liberaba al acoplar y al desacoplar.

Vía limpia (1.23.4, rama `contrib/limit-hands-near-full`): 34/34. Con la 1.23.3 falla
`insertador_no_toma_de_mas` (1 toma de más: el insertador lleva 3 cuando al dron le caben 1 o 2 y el respaldo
lo regresa por código). Sondeo de 28 variantes (cofre, ensambladora y banda; 1 o 3 insertadores normales,
rápidos o de carga masiva): sin límite hubo tomas de más sólo desde cofre (1 por insertador, sin ciclo); con
límite, 0 con un insertador y 1 con tres (carrera por el último lugar, la cubre el respaldo).
