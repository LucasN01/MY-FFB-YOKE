%% Figuras del ensayo en banco con comandos cada 2 ms (tesis, cap. 13)
% Usa las capturas del 29/11/2026 en registros/capturas_vuelo:
%   escalones con el eje trabado (vuelo_ROLL_trabado_20261129_230648, segmento 1) y
%   perfil 'exigente' en vacio (vuelo_ROLL_vacio_20261129_224902, segmento 1).
% Compara la corriente medida con Control_Corriente_Medicion.slx en lazo abierto, con R y L
% del modelo (0,66 ohm, 500 uH) y con las ajustadas en el ensayo (R_aj, L_aj). En vacio,
% ademas, con la tension medida en bornes como entrada. Guarda banco_trabado.png y
% banco_vacio.png en tesis/figuras/control_corriente.
R_aj = 0.916; L_aj = 0.936e-3;
dir_fb = fileparts(mfilename('fullpath'));
reg_fb = fullfile(dir_fb,'..','..','registros','capturas_vuelo');
dirf_fb = fullfile(dir_fb,'..','..','..','tesis','figuras','control_corriente');
mdl_fb = 'Control_Corriente_Medicion'; load_system(fullfile(dir_fb,[mdl_fb '.slx']));
az = [0 .35 .75]; ro = [.8 .25 .1]; gr = [.2 .6 .2];
casos_fb = {'vuelo_ROLL_trabado_20261129_230648.mat', 'banco_trabado.png'
            'vuelo_ROLL_vacio_20261129_224902.mat',   'banco_vacio.png'};
for k_fb = 1:2
    archivo_vuelo = fullfile(reg_fb, casos_fb{k_fb,1}); segmento = 1; usar_banco = 1;
    evalc('Parametros_Medicion'); sim(mdl_fb);
    t_fb = imed_ws(:,1); im_fb = imed_ws(:,2); i0_fb = media_per(I_real, t_fb, Ts);
    evalc('Parametros_Medicion'); R = R_aj; L = L_aj; sim(mdl_fb); i1_fb = media_per(I_real, t_fb, Ts);
    c_fb = load(archivo_vuelo); g_fb = c_fb.cap.seg(1);
    if k_fb == 2   % vacio: ademas con la tension medida en bornes
        evalc('Parametros_Medicion'); R = R_aj; L = L_aj;
        de_fb = sign(duty_ws(:,2)) .* interp1(drv_D_on, drv_D_ef, min(abs(duty_ws(:,2)), drv_D_on(end)));
        ok_fb = ~isnan(g_fb.v_bornes); de_fb(ok_fb) = g_fb.v_bornes(ok_fb) / Vbus;
        duty_ws(:,2) = de_fb; usar_driver = 0; sim(mdl_fb); i2_fb = media_per(I_real, t_fb, Ts);
    end
    ref_fb = interp1((0:numel(cmd_ws(:,2))-1)'*Ts_cmd, cmd_ws(:,2)*I_FS, t_fb, 'previous', 'extrap');
    figure('Position',[50 50 900 420]); hold on
    stairs(t_fb*1e3, ref_fb, 'k:', 'LineWidth', 1);
    plot(t_fb*1e3, im_fb, '.', 'Color', az, 'MarkerSize', 5);
    plot(t_fb*1e3, i0_fb, '-', 'Color', ro, 'LineWidth', 1);
    plot(t_fb*1e3, i1_fb, '-', 'Color', gr, 'LineWidth', 1.2);
    leg_fb = {'I* pedida','medida (ACS712)','modelo: R 0.66 \Omega, L 0.50 mH', ...
        sprintf('modelo: R %.2f \\Omega, L %.2f mH', R_aj, L_aj*1e3)};
    if k_fb == 2, plot(t_fb*1e3, i2_fb, '-', 'Color', [0 0 0], 'LineWidth', 1.2);
        leg_fb{end+1} = 'idem, con la tension medida en bornes'; end
    grid on; xlabel('Tiempo [ms]'); ylabel('Corriente [A]'); legend(leg_fb, 'Location', 'best');
    print(gcf, fullfile(dirf_fb, casos_fb{k_fb,2}), '-dpng', '-r150');
    q_fb = t_fb >= 4e-3;
    e_fb = @(x) sqrt(mean((im_fb(q_fb) - x(q_fb)).^2));
    fprintf('%s: error rms modelo %.3f A, ajustado %.3f A', casos_fb{k_fb,1}, e_fb(i0_fb), e_fb(i1_fb));
    if k_fb == 2, fprintf(', con tension medida %.3f A', e_fb(i2_fb)); end
    fprintf('\n');
end
clear R_aj L_aj dir_fb reg_fb dirf_fb mdl_fb az ro gr casos_fb k_fb t_fb im_fb i0_fb i1_fb i2_fb c_fb g_fb de_fb ok_fb ref_fb leg_fb q_fb e_fb

function y = media_per(ts, t, Ts)
[tu, iu] = unique(ts.Time); c = cumtrapz(tu, ts.Data(iu));
a = max(t - Ts/2, tu(1)); b = min(t + Ts/2, tu(end));
y = (interp1(tu,c,b) - interp1(tu,c,a)) ./ max(b - a, eps);
end
