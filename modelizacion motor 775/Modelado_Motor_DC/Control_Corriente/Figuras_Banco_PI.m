%% Figuras de la compensacion del driver y del lazo de corriente en el banco (tesis, cap. 13)
%   compensacion.png      curva del driver con un ejemplo y efectivo logrado sin/con compensacion
%   banco_pi_lista.png    PI en el Pro Micro, lista de corrientes (vuelo_ROLL_trabado_20261130_000436)
%   banco_pi_exigente.png PI en el Pro Micro, perfil 'exigente' (vuelo_ROLL_trabado_20261130_000541)
dir_fp = fileparts(mfilename('fullpath'));
reg_fp = fullfile(dir_fp,'..','..','registros','capturas_vuelo');
dirf_fp = fullfile(dir_fp,'..','..','..','tesis','figuras','control_corriente');
az = [0 .35 .75]; ro = [.8 .25 .1]; gr = [.2 .6 .2];

%% Compensacion
[ton_fp, tef_fp] = driver_bts7960();
figure('Position',[50 50 1000 420]);
subplot(1,2,1); hold on
plot(ton_fp, tef_fp, 'k-', 'LineWidth', 1.5); plot([0 25], [0 25], 'k:');
t_obj = 6; t_ped = interp1(tef_fp(2:end), ton_fp(2:end), t_obj);
plot([0 t_ped], [t_obj t_obj], '--', 'Color', ro, 'LineWidth', 1.2);
plot([t_ped t_ped], [0 t_obj], '--', 'Color', ro, 'LineWidth', 1.2);
plot([t_obj t_obj], [0 interp1(ton_fp, tef_fp, t_obj)], '--', 'Color', az, 'LineWidth', 1.2);
plot(t_ped, t_obj, 'o', 'Color', ro, 'MarkerFaceColor', ro); plot(t_obj, interp1(ton_fp, tef_fp, t_obj), 's', 'Color', az, 'MarkerFaceColor', az);
text(t_ped + 0.5, t_obj - 1.2, sprintf('se pide %.1f \\mus', t_ped), 'Color', ro);
text(t_obj + 0.5, 1.2, sprintf('pedir 6 \\mus da %.2f \\mus', interp1(ton_fp, tef_fp, t_obj)), 'Color', az);
grid on; xlim([0 25]); ylim([0 25]); xlabel('Pulso pedido t_{on} [\mus]'); ylabel('Pulso efectivo t_{ef} [\mus]');
title('Curva medida del BTS7960');
subplot(1,2,2); hold on
tb = linspace(0, 20, 401);                               % efectivo buscado
sin_c = interp1(ton_fp, tef_fp, tb);                     % se pide lo buscado
tp = interp1([0 1e-6 tef_fp(3:end)], [0 ton_fp(2:end)], tb); tp(tb == 0) = 0;
con_c = interp1(ton_fp, tef_fp, round(tp*8)/8);          % se pide el pulso de la inversa (resolucion 0,125 us)
plot(tb, tb, 'k:'); plot(tb, sin_c, '-', 'Color', ro, 'LineWidth', 1.5); plot(tb, con_c, '-', 'Color', gr, 'LineWidth', 1.5);
grid on; xlabel('Pulso efectivo buscado [\mus]'); ylabel('Pulso efectivo logrado [\mus]');
legend('ideal','sin compensar','con compensacion','Location','northwest'); title('Efecto de la compensacion (20 kHz)');
print(gcf, fullfile(dirf_fp,'compensacion.png'), '-dpng', '-r150');

%% PI en el banco
mdl_fp = 'Control_Corriente_Medicion'; load_system(fullfile(dir_fp,[mdl_fp '.slx']));
casos_fp = {'vuelo_ROLL_trabado_20261130_000436.mat', 'banco_pi_lista.png', [0 40]
            'vuelo_ROLL_trabado_20261130_000541.mat', 'banco_pi_exigente.png', [0 140]};
for k_fp = 1:2
    archivo_vuelo = fullfile(reg_fp, casos_fp{k_fp,1}); segmento = 1; usar_banco = 1;
    evalc('Parametros_Medicion'); sim(mdl_fp);          % captura PI: simula el PI con el techo del banco
    t_fp = imed_ws(:,1); im_fp = imed_ws(:,2); ipi_fp = media_per(I_real, t_fp, Ts);
    ref_fp = interp1((0:numel(cmd_ws(:,2))-1)'*Ts_cmd, cmd_ws(:,2)*I_FS, t_fp, 'previous', 'extrap');
    figure('Position',[50 50 900 400]); hold on
    stairs(t_fp*1e3, ref_fp, 'k:', 'LineWidth', 1);
    plot(t_fp*1e3, im_fp, '.-', 'Color', az, 'MarkerSize', 6);
    plot(t_fp*1e3, ipi_fp, '-', 'Color', gr, 'LineWidth', 1.2);
    grid on; xlim(casos_fp{k_fp,3}); xlabel('Tiempo [ms]'); ylabel('Corriente [A]');
    legend('I* pedida','medida, PI en el Pro Micro','modelo con PI','Location','best');
    print(gcf, fullfile(dirf_fp, casos_fp{k_fp,2}), '-dpng', '-r150');
end
clear dir_fp reg_fp dirf_fp az ro gr ton_fp tef_fp t_obj t_ped tb sin_c tp con_c mdl_fp casos_fp k_fp t_fp im_fp ipi_fp ref_fp

function y = media_per(ts, t, Ts)
[tu, iu] = unique(ts.Time); c = cumtrapz(tu, ts.Data(iu));
a = max(t - Ts/2, tu(1)); b = min(t + Ts/2, tu(end));
y = (interp1(tu,c,b) - interp1(tu,c,a)) ./ max(b - a, eps);
end
