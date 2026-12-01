%% Figuras de Control_Corriente_Simple.slx para la tesis (cap. 13, "Modelo simplificado")
% Mismos ensayos que las figuras del capitulo:
%   simple_pi_pico2.png  PI en la Pico 2 con la media del periodo, eje trabado
%                        (vuelo_ROLL_trabado_20261130_161350, segmento 1; Figuras cc_promedio y cc_limites)
%   simple_vacio.png     lazo abierto en vacio, perfil de peor caso
%                        (vuelo_ROLL_vacio_20261129_224902, segmento 1; Figura cc_banco_vacio)
%   simple_modelo.png, simple_con_pi.png, simple_driver_motor.png: diagramas
% Imprime las diferencias rms que cita el texto. Correr desde esta carpeta.
dir_fs = fullfile(fileparts(mfilename('fullpath')),'..','..','..','tesis','figuras','control_corriente');
reg_fs = fullfile('..','..','registros','capturas_vuelo');
mdl_fs = 'Control_Corriente_Simple';

%% Diagramas
load_system(mdl_fs);
print(['-s' mdl_fs], '-dpng', '-r150', fullfile(dir_fs,'simple_modelo.png'));
print(['-s' mdl_fs '/Modelo con PI'], '-dpng', '-r150', fullfile(dir_fs,'simple_con_pi.png'));
print(['-s' mdl_fs '/Modelo con PI/Driver + motor'], '-dpng', '-r150', fullfile(dir_fs,'simple_driver_motor.png'));

%% Ensayos
casos_fs = {'vuelo_ROLL_trabado_20261130_161350.mat', 'simple_pi_pico2.png', false
            'vuelo_ROLL_vacio_20261129_224902.mat',   'simple_vacio.png',    true};
for k_fs = 1:size(casos_fs,1)
    archivo_vuelo = fullfile(reg_fs, casos_fs{k_fs,1}); segmento = 1;
    evalc('Parametros_Simple'); sim(mdl_fs);
    C = sc_corriente; T = sc_torque; W = sc_velocidad;
    t = C.time*1e3; Iref = C.signals(1).values; Imed = C.signals(2).values;
    Ipi = C.signals(3).values; Iab = C.signals(4).values;
    % Diferencia rms como en Comparar_Vuelo: en los instantes de la medicion, con el modelo
    % promediado en un periodo de PWM (sin el rizado) y sin los dos primeros comandos
    tg = imed_ws(:,1); q = tg >= 2*Ts_cmd; im = imed_ws(q,2);
    rms_ = @(k) sqrt(mean((im - media_periodo(C.time, C.signals(k).values, tg(q), Ts)).^2));
    fprintf('%s: medida - con PI %.3f A rms | medida - sin control %.3f A rms\n', casos_fs{k_fs,1}, rms_(3), rms_(4));
    con_w = casos_fs{k_fs,3};
    az = [0 0.45 0.74]; na = [0.85 0.33 0.10]; gr = [0.47 0.67 0.19];
    figure('Color','w','Position',[50 50 900 280*(2+con_w)]);
    tl = tiledlayout(2+con_w, 1, 'TileSpacing', 'compact');
    nexttile; hold on; grid on
    plot(t, Iref, '--k'); plot(t, Imed, '-', 'Color', az); plot(t, Ipi, '-', 'Color', na); plot(t, Iab, '-', 'Color', gr);
    ylabel('Corriente [A]'); legend('I^* pedida','Medida','Modelo con PI','Modelo sin control','Location','northoutside','Orientation','horizontal');
    nexttile; hold on; grid on
    plot(T.time*1e3, T.signals(1).values*1e3, '-', 'Color', az);
    plot(T.time*1e3, T.signals(2).values*1e3, '-', 'Color', na);
    plot(T.time*1e3, T.signals(3).values*1e3, '-', 'Color', gr);
    ylabel('Torque motor [mN\cdotm]'); legend('Medido (K_t I)','Modelo con PI','Modelo sin control','Location','northoutside','Orientation','horizontal');
    if con_w
        nexttile; hold on; grid on
        wm = W.signals(1).values; wab = W.signals(3).values; tw = W.time*1e3;
        plot(tw, wm, '-', 'Color', az, 'LineWidth', 1.2);
        plot(tw, W.signals(2).values, '-', 'Color', na); plot(tw, wab, '-', 'Color', gr);
        ylabel('Velocidad [rpm]');
        legend('Medida (estimada por FCEM)','Modelo con PI','Modelo sin control','Location','northoutside','Orientation','horizontal');
        f_ = tw > tw(end) - 10;
        fprintf('  velocidad, ultimos 10 ms: medida %.0f rpm, sin control %.0f rpm, con PI %.0f rpm\n', ...
            mean(wm(f_)), mean(wab(f_)), mean(W.signals(2).values(f_)));
    end
    xlabel(tl, 'Tiempo [ms]');
    print(gcf, fullfile(dir_fs, casos_fs{k_fs,2}), '-dpng', '-r150');
end
close_system(mdl_fs, 0);
clear dir_fs reg_fs mdl_fs casos_fs k_fs C T W t Iref Imed Ipi Iab rms_ con_w az na gr tl wm wab tw f_ tg q im

function y = media_periodo(tt, x, t, Ts)
% Media del modelo en un periodo de PWM centrado en cada t (igual que Comparar_Vuelo)
[tu, iu] = unique(tt); c = cumtrapz(tu, x(iu));
a = max(t - Ts/2, tu(1)); b = min(t + Ts/2, tu(end));
y = (interp1(tu,c,b) - interp1(tu,c,a)) ./ max(b - a, eps);
end
