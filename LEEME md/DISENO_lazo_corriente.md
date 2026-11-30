# Diseno: lazo de corriente en el firmware

Estado: **diseno preparado, en espera**. Se retoma cuando el usuario avise que la parte mecanica esta implementada. Nada de esto esta implementado.
Rama futura: `firmware/lazo-corriente`. Clasificacion: **critica** (lazo de control, ISR, PWM, seguridad): implementa Claude, revisa Codex con la lista de control de la seccion 8.

Fundamento: tesis, capitulo 13 (`tesis/capitulos/13_control_corriente.tex`) y sus referencias: apunte de Electronica de Potencia (R. Oros, secc. 7.9), Astrom y Murray (cap. 10 y 11), hojas de datos del RP2350 y del ACS712. Simulacion: `modelizacion motor 775/Control_Corriente/`.

## 0. Condiciones para empezar (todas)

| # | Condicion | Quien |
|---|---|---|
| P1 | Reductoras montadas (roll 1:13,7; pitch 1:19,2) y `Caracterizar_Motor.m` con `cm.reductora = true` en ambos ejes (barrido corto, eje de salida libre, velocidad por AS5600): R, L y Ke del motor solo; J, Tc y B del conjunto; control de la relacion por Ke. PITCH: antes, R y L del motor. Aparte: corriente de despegue con reductora y, recomendado, rendimiento con la celda. `Comparar_Motor_Modelo.m` compara cada caso con su modelo | usuario + Claude |
| P2 | `Parametros_Motor_FFB.m`, `Parametros_Control.m`, `J_eje` e `I_FS` actualizados; `Verificar_Control` y `Estabilidad_Control` corridos de nuevo | Claude |
| P3 | ACS712 de 20 A en serie con **el cable del motor**; divisor 4,7k/6,8k y 2,2 nF junto al pin; GP26 roll, GP27 pitch, GP28 = 5 V del sensor con igual divisor. Limitador (Schottky a 3,3 V) en los tres pines: sin la resistencia de 6,8k el pin recibiria 5 V. Preferible 0,1 % en los divisores | usuario |
| P4 | Resistencia a masa (pull-down, hasta 8,2k por la errata E9 del RP2350) en R_EN/L_EN y en los 4 PWM: con la Pico en reset el puente queda deshabilitado | usuario |
| P5 | Protecciones por hardware definidas: sobretension del bus (TVS o chopper), capacitor de bus, fusible y, recomendado, comparador de sobrecorriente que corte EN | usuario decide |
| P6 | Posicion por simulador, AS5600 o encoders. Los potenciometros usan GP26/27 y **no** pueden convivir con el lazo | - |
| P7 | Ruido del ACS712 medido sin corriente con el divisor (criterio: menor a 0,10 A eficaces). Pico 2, una muestra: 0,083-0,089 A (2026-11-30). Falta medirlo con la media del periodo (decision 4) | usuario + Claude |
| P8 | Ensayo de pulsos cortos del BTS7960 a 20 kHz: ciclo minimo que produce tension y tiempo perdido por pulso, y demora media de conmutacion (corre el centro electrico del pulso). **Hecho en parte (2026-11-29, eje trabado, 5/10/20 kHz):** el pulso efectivo depende solo del ancho pedido; < 5,6 us no conduce, los pulsos largos pierden ~2,3 us (`registros/driver_bts7960_trabado_20261129.csv`, `Control_Corriente/driver_bts7960.m`, tesis cap. 13, "Driver BTS7960 y eleccion de la frecuencia de PWM"). Falta la demora media de conmutacion con osciloscopio y repetirlo con el modulo y la fuente definitivos | usuario + Claude |

Los numeros marcados (*) son hipotesis o salen del motor solo: se recalculan con P1 y P2.

## 1. Decisiones

1. **Bandera `YOKE_CURRENT_CONTROL`** en `mis_defines.h`, por defecto 0. Con 0, el firmware no cambia: mismo PWM de 490 Hz y mismo `MotorDriver`.
2. **Nucleo 1 dedicado.** El nucleo 0 conserva `loop()`, USB, LCD y efectos. Hoy el nucleo 1 no se usa. Motivo: las secciones sin interrupciones del nucleo 0 no retrasan el lazo.
3. **PWM de fase correcta, 20 kHz:** `clkdiv` 1, `TOP` 3749; periodo 2*(TOP+1) = 7500 ciclos a 150 MHz (RP2350, secc. 12.5). Slices 3 (GP6/7, roll) y 4 (GP8/9, pitch), arrancados juntos con `pwm_set_mask_enabled` (reemplaza **todo** el registro: incluir el slice auxiliar y los ya activos). A y B se escriben en una sola operacion (`pwm_set_both_levels`). Esquema signo-magnitud, como hoy. Nivel maximo `floor(3750*220/255)` = 3235.
   **Compensacion del driver (P8):** el nivel no sale directo de `v*/Vbus`. Se calcula el pulso efectivo buscado `t_ef = |v*|*Ts/Vbus` y se pide el `t_on` de la inversa de la curva medida (tabla de 9 puntos de `driver_bts7960.m`, interpolacion lineal; 0 -> 0 y apenas sobre 0 -> 5,62 us). Sin compensar, a 20 kHz las corrientes chicas no se alcanzan (simulado: 0,25 A con 0,27 A de error; compensado 0,027 A). Con las ganancias recalculadas, la tabla corrida +-1 us da llegadas de 0,62 y 0,85 ms: el integrador corrige (tesis cap. 13).
4. **Muestreo.** Con polaridad normal, el contador en 0 es el centro del pulso (ahi se actualiza el nivel) y en `TOP` es el centro del tiempo apagado. Un slice auxiliar sin pin (8 a 11), en modo **libre** con TOP 7499 y contador inicial 2985 = 7500-(3750+765), genera `PWM_IRQ_WRAP_1` (habilitada desde el nucleo 1) **5,1 us despues de TOP**.
   **Medicion promediada (2026-12-01, reemplaza las conversiones dentro del ISR):** el ADC convierte sin parar, por turno (round robin), GP26 (roll), GP27 (pitch), GP28 (5 V) y GP29 (VSYS/3), una muestra cada 2,083 us (`adc_set_clkdiv(99)`: 100 ciclos de 48 MHz), y un canal DMA en modo continuo (`dma_encode_endless_transfer_count`) las deja en un anillo de 512 muestras alineado a 1 KB. Son 24 muestras por periodo, 6 por canal; como el anillo es multiplo de 4, la posicion `q` es del canal `q & 3`. El ISR no espera al ADC: lee la posicion de escritura del DMA y toma la media de las 24 ultimas (el periodo que termina 5,1 us despues de TOP) para `cod` de cada eje y `cod5`. La media de un periodo entero es la corriente media aunque cambie el ciclo, asi que el rizado del PWM, el RC del divisor y la demora del driver ya no dependen del instante de muestreo: este solo fija el retardo. El ruido baja: medido 0,083 A rms con una muestra (banco, Pico 2, 2026-11-30, gaussiano y sin correlacion entre muestras) y, con 6 muestras, 0,034 A si es blanco; **a medir** con `captura_vuelo_pico2.ino` (comando `a`). GP23 en 1: regulador de la Pico 2 en PWM, menos rizado en ADC_VREF (hoja de datos de la Pico 2, secc. 5.3 y 5.4). Preparado para el banco (sketch, `cv.promedio` en `Capturar_Vuelo` y `prom_adc` en el modelo), **falta el ensayo**; simulado con ruido blanco: rizado medido 0,121 -> 0,049 A y corriente real 0,043 -> 0,018 A rms, llegada 0,25 -> 0,47 ms.
5. **Tiempos.** Quedan unos 20 us hasta la actualizacion del nivel. Presupuesto del ISR: 12 us en el peor caso, **a medir**; con la medicion promediada no hay esperas del ADC (leer 24 muestras de RAM es menos de 1 us). Controles en lugar de la espera acotada: el avance del DMA entre ISR debe ser 24 ± 4 muestras (si no, `Falla`: ADC detenido o reloj distinto de 48 MHz) y GP29 debe dar VSYS/3 (orden de canales; se comprueba en `Cero`). El atraso se mide con el contador auxiliar: menor a 150 al entrar y a 2985 al salir. Los ISR perdidos enteros se detectan con el temporizador de 1 us. El retardo real es de 0,4 periodos, menor que el supuesto en la tesis:

| Retardo muestra-nivel | Margen de fase / ganancia | Con L -30 % |
|---|---|---|
| 20 us (normal) | 71,3° / 15,7 dB | 69,4° / 12,8 dB |
| 50 us (supuesto en la tesis) | 60,8° / 10,2 dB | 54,5° / 7,4 dB |
| 70 us (si se pierde la actualizacion) | 54,2° / 8,5 dB | 45,6° / 5,8 dB |

Con la medicion promediada (`Estabilidad_Control.m`, seccion "Medicion promediada"; la media de un periodo equivale a 25 us mas de retardo):

| Medicion, 20 us antes del nivel | L 0,936 mH | L 0,80 mH | L 0,50 mH (LCR) |
|---|---|---|---|
| Una muestra | 71,4° / 15,4 dB | 69,7° / 14,1 dB | 60,7° / 10,2 dB |
| **Media de 1 periodo (elegida)** | 62,6° / 11,1 dB | 59,6° / 9,8 dB | 44,9° / 6,0 dB |
| Media de 2 periodos (descartada) | 54,3° / 9,0 dB | 50,1° / 7,7 dB | 31,5° / 4,0 dB |

La media de 1 periodo deja el margen que ya suponia la tesis (60,8° / 10,2 dB) y la llegada sigue muy por debajo de 2 ms.

6. **Binario en RAM** (`pico_set_binary_type(myk_corriente copy_to_ram)`; hoy el binario ocupa unos 61 KB): `__not_in_flash_func` solo no alcanza, porque con `-Os` quedan en flash funciones en linea, `memcpy` y `memset`. Literales `float` con sufijo `f`. Verificar lectura y escritura de la EEPROM emulada y el `.map`. `multicore_launch_core1` bloquea por FIFO: lanzarlo despues de `watchdogBegin`.
   **Guardado en flash:** solo con el nucleo 1 ya listo. El nucleo 0 pide apagado y espera confirmacion (hasta 5 ms); EN queda en 0 hasta terminar. Sin confirmacion: `menu.finishSave(false)` (si no, `savePending()` se repite para siempre) y falla. Durante el guardado rige `YOKE_WDT_FLASH_MS`, y el plazo de comando no cuenta porque el estado es `Apagado`.
7. **Comando del nucleo 0 al 1:** una palabra de 32 bits con los dos comandos en enteros de 16 bits (`u*30000`), coherente por ser una sola escritura (no finitos a 0 **antes** de convertir a entero), y un contador de secuencia con barrera. Sin mutex ni FIFO bloqueante.
8. **`MotorDriver` conserva su interfaz.** Con la bandera en 1, `setCommand` publica el comando, `stop()` publica 0 y **nadie mas escribe los pines**: `hal::pwmWrite` reasigna la funcion del pin en cada llamada y anularia la proteccion del HardFault. `begin()` con la bandera en 1 deja EN en 0, sin `pwmWrite` ni `pwmSetup` de 490 Hz. El signo del sensor (`dir`) es independiente de `ROLL/PITCH_MOTOR_DIRECTION`, que ya se aplica en `main.cpp`. `getLastAppliedPWM` sigue devolviendo el equivalente `u*255` para no romper el registro ni `comparar_ensayo`.
9. **El limitador de topes, el corte por AS5600 y los demas cortes no cambian:** actuan sobre `u`, antes del lazo.

## 2. Algoritmo por eje (cada 50 us)

```
i    = dir * (cod/cod5 - r0) * 50          // A. cod y cod5: medias del ultimo periodo (6 muestras). r0 = promedio de cod/cod5 en el cero; ratiometrico: se cancelan Vref, k_div y V5
Iref = clamp(u,±220/255)*I_FS ; Iref = clamp(Iref, ±I_perm)     // I_perm sale de I2t
e    = Iref - i
v    = Kp*e + x ;  vs = clamp(v, ±Vmax)                          // Vmax = 220/255*24 V
x   += Ki*Ts*(e + (vs-v)/Kp)                                     // anti-windup por recalculo
nivel = round(|vs|/24*3750) ; signo elige la rama, la otra en 0  // valido desde el proximo contador 0
```

| Constante | Roll | Pitch | Origen |
|---|---|---|---|
| `I_FS` | 5 A (*) | 4 A (*) | tesis 13.3 |
| Kp | 5,88 V/A | igual (*) | L*wc, fc = 1 kHz; L = 0,936 mH del ensayo en banco (tesis cap. 13) |
| Ki | 5755 V/(A s) | igual (*) | R*wc; R = 0,916 ohm del ensayo en banco |
| I2t: Icont / tau | 1,8 A / 30 s (*) | igual (*) | Ensayo 6 / hipotesis |
| Corte por sobrecorriente | 8 A (*) | 7 A (*) | hipotesis |

- **`cod5`:** ultima lectura valida (4,5 a 5,5 V) filtrada. Una lectura invalida no se usa, solo cuenta para su falla.
- **Sin** prealimentacion `R*Iref` ni `Ke*w` (no mejoraron en simulacion).
- **I2t:** estado `q += (i^2 - q)*Ts/tau`. Si `q` supera `0,9*Icont^2`, `I_perm` baja en recta hasta `Icont` al llegar a `Icont^2`. Con tau = 30 s, desde frio y 4,31 A, empieza a limitar a 5,1 s y llega a 1,8 A cerca de 5,7 s (3,45 A: 8,4 y 9,5 s). Limita, no corta. `q` arranca en 0 solo tras un encendido; tras cualquier otro reset arranca en `0,9*Icont^2`, porque el motor puede estar caliente.
- **Zona de pulsos cortos:** se compensa con la tabla del paso 3 (P8, decidido 2026-11-29).

## 3. Estados

`Apagado` (EN en 0, niveles 0) -> `Cero` -> `Listo` -> `Activo`; `Falla` desde cualquiera.

- **Cero:** EN en 0, descartar 5 ms y tomar 2000 muestras por eje (100 ms). Valido si `r0` esta a menos de 1,0 A de 0,5 (divisores de 1 % admiten hasta 0,41 A) y el desvio es menor a 0,20 A. Si no, `Falla`. Se repite al salir de `Apagado`; nunca con EN en 1.
- **Seguimiento del cero (2026-12-01):** con EN en 0 desde hace mas de 5 ms (la corriente se extingue con tau ~1 ms; con EN en 0 el puente no conduce aunque el motor gire, salvo que la FCEM supere el bus), cada periodo `r0 += (cod/cod5 - r0)/2000` (filtro de 0,1 s), con los mismos limites que `Cero`. Asi el cero se corrige cada vez que el eje queda sin fuerza (simulador en pausa, FFB apagado, menu) y no solo al encender. Con EN en 1 no se toca: con corriente circulando no se puede distinguir el cero. Las derivas de los 5 V las cancela la medicion ratiometrica; queda la del propio ACS712 (temperatura), que se mide en banco con `cero_deriva_A` de `captura_vuelo_pico2.ino` en una corrida larga.
- **SinPotencia (no enclavado):** 24 V apagados con USB conectado es un uso normal. v saturada mas de 5 ms, |i| promedio < 0,3 A y |Iref| > 0,3 A: `x = 0`, EN en 0 y reintento cada 1 s. Evita acumular 20,7 V y el golpe al encender la fuente. Lo mejor es medir los 24 V (decision 11.4).
- **Activo:** `x` en 0 al entrar; EN en 1 con nivel 0.
- **Sin comando nuevo:** 6 ms -> `Iref = 0`; 20 ms -> `Apagado`.
- **`Apagado` pedido por el nucleo 0:** `stop()` solo pide `Iref = 0`. El guardado en flash y el menu piden EN en 0.

## 4. Fallas (enclavadas: EN en 0 y niveles 0 en el mismo ISR)

| Falla | Condicion |
|---|---|
| Sobrecorriente | \|i\| mayor al corte en 2 muestras seguidas (100 us) |
| Sensor fuera de rango | codigo < 60 o > 3600 (unos ±24 A), una muestra (divisor desconectado da 0 V). Referencia a 5 V: cero 1835, ±8 A = 1248/2422, ±20 A = 367/3303 |
| 5 V fuera de rango | fuera de 4,5 a 5,5 V, 4 lecturas seguidas |
| Sensor o cableado invertido | v saturada, signo contrario y \|i\| > 1 A **creciente**, 3 muestras. Respaldo: la sobrecorriente; con realimentacion positiva se llega a 8 A en 0,2 ms (41 A/ms) y el pico puede ser 12-14 A |
| Lazo abierto | solo con 24 V confirmados: v saturada y \|i\| < 10 % de \|Iref\| (y \|Iref\| > 0,5 A) durante 50 ms (*). Sin medicion de 24 V queda `SinPotencia` |
| ISR tardio | actualizacion perdida 3 veces seguidas, o mas de 10 por segundo |
| No finito | `v`, `x` o `i` no finitos |

- **Nucleo 1 colgado.** El slice conserva el ultimo nivel y, trabado, la corriente tenderia a 23,8 A: el watchdog de 250 ms es tarde. Si el latido no avanza en 4 ms (dos ciclos), el nucleo 0 pone EN en 0 (`sio_hw->gpio_clr`), lo enclava y deja de alimentar. El `watchdogFeed` de `main.cpp`, hoy antes del control de 2 ms, pasa a despues y compara ahi el latido.
- **Nucleo 0 colgado:** plazos de comando de 6 y 20 ms.
- **HardFault.** `hardfaultCapture` baja EN y pasa los PWM a SIO, pero el otro nucleo sigue vivo y podria volver a subir EN. Se agrega `motorInhibit` (volatile, en RAM): es lo primero que escribe el handler; el ISR la lee antes de subir EN y la relee despues. Tambien bloquea `mark()`, que si no pisaria el bit de falla en `scratch[0]`.
- **Rearme:** el reset del watchdog es automatico, asi que no basta con enclavar en RAM. Si `resetReason` es Wdt o hay `bootFault`, se arranca en `Falla` hasta apagar y encender (o boton, decision 11.3).
- **Pilas:** el SDK no pone MSPLIM por defecto (`PICO_USE_STACK_GUARDS` = 0): definirlo para ambos nucleos. Con MSPLIM el marco de excepcion puede no existir: `isr_hardfault` limpia MSPLIM antes de leerlo.

## 5. Archivos

| Archivo | Contenido |
|---|---|
| `include/CurrentController.h` (nuevo) | PI con recalculo, I2t y limites. Sin HAL: se prueba en PC |
| `include/CurrentSense.h` (nuevo) | codigo a amperes, cero, rangos. Sin HAL |
| `include/CurrentSupervisor.h` (nuevo) | estados, fallas, plazos, empaquetado del comando. Sin HAL |
| `include/hal/hal_current.h`, `src/hal/rp2350/current_loop.cpp` (nuevos) | nucleo 1, slices, ADC, ISR |
| `include/MotorDriver.h`, `include/mis_defines.h`, `src/main.cpp`, `CMakeLists.txt` | bandera, publicacion, latido, variante `myk_corriente`, `pico_multicore` |
| `include/PicoLog.h`, `src/main.cpp` | linea nueva `I` a 50 Hz: i, Iref, v, I2t, estado y falla por eje. Las lineas actuales no cambian |
| `tests/current_checks.h` (nuevo), `tests/vectores_corriente.csv` (nuevo, exportado de MATLAB) | pruebas |

`static_assert`: bandera 1 y `YOKE_POSITION_SOURCE == 2` no compila; `MOTOR_PWM_HARD_LIMIT` sigue siendo el techo. Rafaga en RAM (500 muestras por eje a 20 kHz) que se vuelca por USB a pedido, para comparar con Simulink; solo en banco.

## 6. Invariantes

- I1. `|nivel| <= 3235` siempre; nunca las dos ramas de un eje con nivel distinto de 0 en el mismo periodo.
- I2. `|Iref| <= 0,863*I_FS` y `<= I_perm`. Comando 0 o no finito: `Iref = 0`.
- I3. Ante cualquier falla, EN queda en 0 dentro del ISR que la detecta y no vuelve a 1 sin apagar y encender (o boton).
- I4. Con la bandera en 0, el comportamiento es identico al actual.
- I5. El nucleo 0 no toca slices 3 y 4, sus pines, EN ni el ADC con la bandera en 1 (salvo HardFault y el corte por latido detenido, que solo baja EN).
- I6. El lazo de 2 ms no espera nunca al nucleo 1, salvo antes de guardar en flash.

## 7. Pruebas y criterios

**PC (`probar.ps1`):** PI contra vectores de MATLAB (tolerancia 1e-3 A y 1e-2 V); saltos de ±4,31 A; saturacion sin cola; I2t; cada falla y su borde; plazos; empaquetado coherente; no finitos; bandera 0 sin cambios. Compilan todas las variantes.

**Banco, en este orden, sin pasar al siguiente si falla** (fuente de 24 V con fusible):
1. Motor desconectado: osciloscopio en PWM, EN y GPIO de prueba del ISR. 20 kHz ± 0,1 %; muestra a 5,1 ± 0,3 us de TOP; ISR < 12 us; EN en 0 durante reset y cero.
2. Motor desconectado: inyectar cada falla (sensor desconectado, 5 V cortados, comando detenido, HardFault en cada nucleo, guardado en flash). EN en 0: menos de 0,1 ms en sobrecorriente; menos de 25 ms sin comando.
3. **Sentido** (antes del PI): lazo abierto en rampa de 0 a 12 % con corte a 2 A (a 3 % el pulso, 1,5 us, es del orden de las demoras del driver y puede no circular nada), rotor trabado: signo de corriente y de giro correcto en cada eje.
4. Rotor trabado, 1 y 2 A: llegada < 1 ms, sobrepico < 15 %, error final < 0,15 A; NRMSE contra Simulink < 10 %. Despues 4,31 A, pulsos de 0,5 s.
5. Respuesta en frecuencia: margen de fase estimado > 45 grados.
6. Eje libre y movido a mano; tension del bus al regenerar, bajo el limite de P5.
7. Termico: 1,8 A, 30 min, rotor trabado; carcasa < 55 C.
8. Recien despues: mecanismo completo y efectos, con `I_FS` al 25, 50 y 100 %.

## 8. Lista de control para la revision (se copia a `tmp/lista_control_lazo_corriente.md`)

1. Signo: sensor, direccion de motor y rama; un error no da realimentacion positiva sin detectarse.
2. Ninguna funcion ni constante del nucleo 1 en flash (ver `.map`), incluidas las de la libreria `float` y la tabla de vectores.
3. Guardado en flash con el nucleo 1 activo. 4. HardFault en cada nucleo. 5. Nucleo 1 colgado: EN y watchdog.
6. Nucleo 0 colgado: 6 ms y 20 ms. 7. Coherencia del comando entre nucleos (barreras, desgarro, secuencia que da la vuelta).
8. Actualizacion del nivel en el contador 0 y las dos ramas nunca activas a la vez al cambiar de signo.
9. Fase del slice auxiliar: no deriva y sobrevive a un reinicio del lazo. 10. Conversion ADC: canal correcto, sin muestra vieja del FIFO.
11. Cero: rechaza con corriente circulando y con sensor ausente. 12. Anti-windup e I2t en bordes, NaN e infinito.
13. Ninguna falla se rearma sola, tampoco a traves del reset del watchdog. 14. Bandera 0: binario equivalente; `comparar_ensayo` sin cambios.
15. Presupuesto del ISR medido, no estimado. 16. Limitador de topes y cortes existentes siguen aguas arriba.
16b. 24 V apagados y encendidos con comando activo: sin golpe. 16c. Espera del ADC acotada; HardFault de un nucleo con el otro por subir EN.
17. Erratas del RP2350 (ADC y pull-down de GPIO) revisadas. 18. Pilas y MSPLIM de ambos nucleos.

## 9. Partes (una por sesion)

1. Controlador, sensor y supervisor puros, con pruebas y vectores (Claude). 2. HAL del nucleo 1, `MotorDriver`, `main.cpp`, variante (Claude). 3. Registro, rafaga y herramientas de PC (mecanica: Codex con especificacion cerrada). 4. Banco. Version con `nueva-version.ps1` despues del "aprobado" de cada parte con codigo.
Se divide porque hay archivos nuevos, logica con estado y dos nucleos.

## 10. Documentacion afectada

- `LEEME md/LEEME_PICO2.md` (pines GP26 a GP28, EN), `ENSAYOS.md` (linea `I`, ensayos de banco), `LEEME_POTENCIOMETROS.md` (incompatibilidad), `AJUSTE_FUERZAS_Y_MOVIMIENTO.md` (unidades de fuerza con la bandera en 1): en la misma rama que el codigo.
- Tesis (capitulo 13 y 01): **preguntar al usuario** al retomar; la edita Claude al aprobar la revision.

## 11. Decisiones pendientes del usuario al retomar

1. `I_FS` definitivo por eje. 2. Protecciones de hardware (P5). 3. Si la falla se rearma solo al apagar y encender (propuesto) o con boton. 4. Medir los 24 V con el ADS1115 (recomendado: distingue fuente apagada de lazo abierto). 5. Tesis.

## 12. Revision del diseno

Embedded Firmware Engineer, 2026-11-24: "requiere cambios" (6 criticos, 9 importantes, 6 menores). Claude verifico contra el codigo y el SDK los puntos comprobables y los aplico todos; las demoras del BTS7960 quedan a confirmar en P8. No hubo segunda ronda.
