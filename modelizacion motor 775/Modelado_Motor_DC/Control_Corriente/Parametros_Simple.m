%% Parametros de Control_Corriente_Simple.slx
% Son los de Control_Corriente_Medicion (Parametros_Medicion.m: captura, segmento, motor, PI,
% driver y sensor) con usar_banco = 0, porque el modelo simple simula el PI y el lazo abierto a
% la vez: el PI usa la compensacion del driver (usar_comp) y el lazo abierto no compensa.
% Variables que se pueden fijar antes: archivo_vuelo, segmento (igual que en Parametros_Medicion).
% Agrega la velocidad "medida" w_med_ws [rad/s]: las capturas del banco no tienen encoder, asi que
% se estima por la fuerza contraelectromotriz en cada comando de 2 ms con la tension media en
% bornes (v_bornes) y la corriente medida:
%     w = (v_bornes - R*I_media - L*(I_fin - I_inicio)/Ts_cmd) / Ka
% Con el eje trabado debe dar cerca de 0 (sirve de control). Cuando haya AS5600, reemplazarla.

usar_banco = 0;
Parametros_Medicion;

w_med_ws = [0 0; t_fin_control 0];
if hay_medicion && isfield(cap.seg, 'v_bornes')
    sg_ps = cap.seg(segmento);
    npc_ps = round(Ts_cmd / cap.dt);
    vb_ps = sg_ps.v_bornes(:);
    n_ps = min(numel(vb_ps), floor(size(imed_ws,1) / npc_ps));
    I_ps = reshape(imed_ws(1:n_ps*npc_ps, 2), npc_ps, n_ps);
    w_ps = (vb_ps(1:n_ps) - R*mean(I_ps,1)' - L*(I_ps(end,:) - I_ps(1,:))'/Ts_cmd) / Ka;
    ok_ps = ~isnan(w_ps);
    if any(ok_ps)
        if ~all(ok_ps)
            % v_bornes es NaN en los comandos del sentido que no mide el divisor
            fprintf('Velocidad medida: %d de %d comandos sin tension en bornes; se mantiene el valor anterior.\n', ...
                sum(~ok_ps), n_ps);
            w_ps = fillmissing(w_ps, 'previous'); w_ps(isnan(w_ps)) = 0;
        end
        w_med_ws = [(0:n_ps-1)' * Ts_cmd, w_ps];
        fprintf('Velocidad medida: estimada por FCEM (sin encoder), %.0f rpm maximo.\n', max(abs(w_ps))*30/pi);
    else
        fprintf('Velocidad medida: la captura no tiene tension en bornes; queda en 0.\n');
    end
else
    fprintf('Velocidad medida: sin captura con tension en bornes; queda en 0.\n');
end
clear sg_ps npc_ps vb_ps n_ps I_ps w_ps ok_ps
