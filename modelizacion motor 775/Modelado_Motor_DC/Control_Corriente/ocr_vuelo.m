function [ocr, top, D_obj] = ocr_vuelo(u, I_FS, R_map, Vbus, f, compensar)
% Comandos u (-1..1) -> OCR con signo para captura_vuelo.ino (PWM centrado, modo 8).
%   D_obj = u*I_FS*R_map/Vbus: ciclo EFECTIVO buscado (con el eje trabado deja u*I_FS).
%   compensar = true: se pide el pulso que, segun la curva medida del BTS7960
%   (driver_bts7960.m), entrega ese ciclo efectivo. false: se pide D_obj tal cual.
% top = 8 MHz / f; el pulso dura OCR*2/16 MHz = OCR/(f*top) s.
top = round(8e6/f);
D_obj = u(:) * I_FS * R_map / Vbus;
t_obj = abs(D_obj) / f * 1e6;                       % us efectivos buscados
if compensar
    [ton, tef] = driver_bts7960(f);
    % inversa: tramo 0 -> 0 y, apenas por encima de 0, el pulso donde el driver empieza a conducir
    tin = [0, 1e-3, tef(3:end)]; tout = [0, ton(2:end)];
    t_pedido = interp1(tin, tout, t_obj, 'linear', 'extrap');
    t_pedido(t_obj <= 0) = 0;
else
    t_pedido = t_obj;
end
ocr = sign(D_obj) .* round(t_pedido * 1e-6 * f * top);
end
