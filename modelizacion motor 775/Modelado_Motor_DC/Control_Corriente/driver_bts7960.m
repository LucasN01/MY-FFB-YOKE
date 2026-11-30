function [ton, tef] = driver_bts7960(fs)
% Curva medida del BTS7960 (modulo IBT-2): ancho de pulso pedido t_on -> ancho efectivo t_ef
% (la tension media que llega al motor es t_ef*f*Vbus). Ensayo con el eje trabado, 0,3 a 8 A,
% probar_motor.ino comando "t", 2026-11-29 (registros/driver_bts7960_trabado_20261129.csv).
% El resultado depende solo de t_on, no de la frecuencia (5, 10 y 20 kHz dieron lo mismo):
% valores promedio de las tres frecuencias. Por debajo de ~5,6 us el driver no conduce; en
% pulsos largos pierde ~2,3 us fijos. El cero de 5,62 us sale de extrapolar el tramo 6-8 us.
% Con fs (Hz) se agrega el punto t_on = periodo, con la perdida fija de los pulsos largos.
ton = [0 5.62 6    8    10   12   15    20    25   ];   % us
tef = [0 0    0.43 2.70 6.15 9.00 12.67 17.76 22.78];   % us
if nargin > 0 && ~isempty(fs)
    T = 1e6/fs;
    if T > ton(end), ton(end+1) = T; tef(end+1) = T - (ton(end-1) - tef(end)); end
    k = ton <= T; ton = ton(k); tef = tef(k);
end
end
