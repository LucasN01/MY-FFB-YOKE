%% Figuras de la compensacion del driver y del lazo de corriente en el banco (tesis, cap. 13)
%   compensacion.png      curva del driver con un ejemplo y efectivo logrado sin/con compensacion
%   banco_pi_lista.png    PI en el Pro Micro, lista de corrientes (vuelo_ROLL_trabado_20261130_000436)
%   banco_pi_exigente.png PI en el Pro Micro, perfil 'exigente' (vuelo_ROLL_trabado_20261130_000541)
%   promedio_pico2.png    Pico 2: una muestra frente a la media del periodo (161221 / 161350)
%   limites_pi.png        Pico 2: salto con mayor sobrepico frente a la I* maxima y el corte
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
%% PI en la Raspberry Pi Pico 2 (perfil 'exigente', vuelo_ROLL_trabado_20261130_144458)
archivo_vuelo = fullfile(reg_fp, 'vuelo_ROLL_trabado_20261130_144458.mat'); segmento = 1; usar_banco = 1;
evalc('Parametros_Medicion'); sim(mdl_fp);
t_fp = imed_ws(:,1); im_fp = imed_ws(:,2); ipi_fp = media_per(I_real, t_fp, Ts);
ref_fp = interp1((0:numel(cmd_ws(:,2))-1)'*Ts_cmd, cmd_ws(:,2)*I_FS, t_fp, 'previous', 'extrap');
figure('Position',[50 50 900 400]); hold on
stairs(t_fp*1e3, ref_fp, 'k:', 'LineWidth', 1);
plot(t_fp*1e3, im_fp, '.-', 'Color', az, 'MarkerSize', 6);
plot(t_fp*1e3, movmedian(im_fp, 3), '-', 'Color', ro, 'LineWidth', 1);
plot(t_fp*1e3, ipi_fp, '-', 'Color', gr, 'LineWidth', 1.2);
grid on; xlim([0 70]); xlabel('Tiempo [ms]'); ylabel('Corriente [A]');
legend('I* pedida','medida, PI en la Pico 2','medida, mediana de 3 muestras','modelo con PI','Location','best');
print(gcf, fullfile(dirf_fp, 'banco_pi_pico2.png'), '-dpng', '-r150');

%% Ejemplo de saturacion: salto de 0 a 4,3 A con el techo de 6,06 V del banco (modelo)
evalc('Parametros_Medicion'); usar_banco = 0; Vmax = 6.06;
cmd_ws = [0 0; 1e-3 4.3/I_FS; 5e-3 0]; t_fin_control = 8e-3; sim(mdl_fp);
tt_fp = (0:2.5e-6:t_fin_control)';
[tu_, iu_] = unique(I_real.Time); ii_fp = movmean(interp1(tu_, I_real.Data(iu_), tt_fp), 20);
[tv_, iv_] = unique(V_motor.Time); vv_fp = interp1(tv_, V_motor.Data(iv_), tt_fp, 'previous');
sat_fp = abs(abs(vv_fp) - Vmax) < 1e-6;
figure('Position',[50 50 900 520]);
subplot(2,1,1); hold on
stairs(I_ref.Time*1e3, I_ref.Data(:), 'k:', 'LineWidth', 1); plot(tt_fp*1e3, ii_fp, 'Color', az, 'LineWidth', 1.3);
grid on; xlim([0 8]); ylabel('Corriente [A]'); legend('I* pedida','corriente media','Location','northeast');
subplot(2,1,2); hold on
yl = [-7.5 7.5]; d_ = diff([0; sat_fp; 0]); ini_ = find(d_ == 1); fin_ = find(d_ == -1) - 1; hp_ = [];
for q_ = 1:numel(ini_)
    x1 = tt_fp(ini_(q_))*1e3; x2 = tt_fp(fin_(q_))*1e3;
    hp_ = patch([x1 x2 x2 x1], [yl(1) yl(1) yl(2) yl(2)], [1 .9 .8], 'EdgeColor', 'none');
    fprintf('saturada de %.2f a %.2f ms (%.2f ms)\n', x1, x2, x2 - x1);
end
hv_ = plot(tt_fp*1e3, vv_fp, 'Color', ro, 'LineWidth', 1.3); hm_ = yline(Vmax, 'k--'); yline(-Vmax, 'k--');
grid on; xlim([0 8]); ylim(yl); xlabel('Tiempo [ms]'); ylabel('Tension pedida por el PI [V]');
legend([hp_ hv_ hm_], {'salida saturada','tension pedida','techo \pm6,06 V'}, 'Location','southeast');
print(gcf, fullfile(dirf_fp, 'saturacion.png'), '-dpng', '-r150');
fprintf('llega al 95%% en %.2f ms\n', (tt_fp(find(ii_fp > 0.95*4.3, 1)) - 1e-3)*1e3);

%% Medicion promediada en la Pico 2 (1/12/2026): una muestra (161221) frente a la media del periodo (161350)
%  promedio_pico2.png: mismo perfil 'exigente', segmento 1, 20 a 45 ms, y distribucion del ruido con I* = 0
cp_fp = {'vuelo_ROLL_trabado_20261130_161221.mat','una muestra por periodo'; 'vuelo_ROLL_trabado_20261130_161350.mat','media del periodo (6 muestras)'};
figure('Position',[50 50 1000 720]); zr_fp = cell(1,2);
for k_fp = 1:2
    archivo_vuelo = fullfile(reg_fp, cp_fp{k_fp,1}); segmento = 1; usar_banco = 1;
    evalc('Parametros_Medicion'); evalc('sim(mdl_fp)');
    t_fp = imed_ws(:,1); im_fp = imed_ws(:,2); ipi_fp = media_per(I_real, t_fp, Ts);
    ref_fp = interp1((0:numel(cmd_ws(:,2))-1)'*Ts_cmd, cmd_ws(:,2)*I_FS, t_fp, 'previous', 'extrap');
    subplot(3,1,k_fp); hold on
    stairs(t_fp*1e3, ref_fp, 'k:', 'LineWidth', 1);
    plot(t_fp*1e3, im_fp, '.-', 'Color', az, 'MarkerSize', 6);
    plot(t_fp*1e3, ipi_fp, '-', 'Color', gr, 'LineWidth', 1.2);
    grid on; xlim([20 45]); ylabel('Corriente [A]'); title(['Pico 2, ' cp_fp{k_fp,2}]);
    legend('I* pedida','medida','modelo con PI','Location','best');
    % ruido con I* = 0: segunda mitad de cada comando en 0 precedido por otro en 0, en todos los segmentos
    c_fp = load(archivo_vuelo); c_fp = c_fp.cap; z_fp = [];
    for s_fp = 1:numel(c_fp.seg)
        g_fp = c_fp.seg(s_fp); i_fp = g_fp.i(:); u_fp = g_fp.u(:);
        for j_fp = 2:min(numel(u_fp), floor(numel(i_fp)/20))
            if u_fp(j_fp) == 0 && u_fp(j_fp-1) == 0, w_fp = i_fp(20*(j_fp-1)+(11:20)); z_fp = [z_fp; w_fp - mean(w_fp)]; end %#ok<AGROW>
        end
    end
    zr_fp{k_fp} = z_fp;
end
xlabel('Tiempo [ms]');
subplot(3,1,3); hold on; be_fp = -0.4:0.02:0.4;
histogram(zr_fp{1}, be_fp, 'Normalization', 'probability', 'FaceColor', ro, 'FaceAlpha', 0.5);
histogram(zr_fp{2}, be_fp, 'Normalization', 'probability', 'FaceColor', az, 'FaceAlpha', 0.5);
grid on; xlabel('Corriente medida con I* = 0, respecto de su media [A]'); ylabel('Fraccion de muestras');
legend(sprintf('una muestra: %.3f A rms', std(zr_fp{1})), sprintf('media del periodo: %.3f A rms', std(zr_fp{2})), 'Location', 'northeast');
print(gcf, fullfile(dirf_fp, 'promedio_pico2.png'), '-dpng', '-r150');

%% Limites de la corriente: el salto a la I* maxima con el mayor pico de la captura promediada (161350)
archivo_vuelo = fullfile(reg_fp, cp_fp{2,1}); c_fp = load(archivo_vuelo); c_fp = c_fp.cap; best_fp = [0 1 1];
for s_fp = 1:numel(c_fp.seg)
    u_fp = c_fp.seg(s_fp).u(:)*c_fp.I_FS; i_fp = c_fp.seg(s_fp).i(:);
    for j_fp = 2:min(numel(u_fp), floor(numel(i_fp)/20))
        if u_fp(j_fp) > abs(u_fp(j_fp-1)) + 0.3 && u_fp(j_fp) > 0.9*0.863*c_fp.I_FS
            o_fp = max(i_fp(20*(j_fp-1)+(1:20))); if o_fp > best_fp(1), best_fp = [o_fp s_fp j_fp]; end
        end
    end
end
segmento = best_fp(2); usar_banco = 1; evalc('Parametros_Medicion'); evalc('sim(mdl_fp)');
t_fp = imed_ws(:,1); im_fp = imed_ws(:,2); ipi_fp = media_per(I_real, t_fp, Ts);
ref_fp = interp1((0:numel(cmd_ws(:,2))-1)'*Ts_cmd, cmd_ws(:,2)*I_FS, t_fp, 'previous', 'extrap');
t0_fp = (best_fp(3)-1)*2;                                   % ms en que empieza el comando del salto
figure('Position',[50 50 900 420]); hold on
stairs(t_fp*1e3 - t0_fp, ref_fp, 'k:', 'LineWidth', 1.2);
plot(t_fp*1e3 - t0_fp, im_fp, '.-', 'Color', az, 'MarkerSize', 8);
plot(t_fp*1e3 - t0_fp, ipi_fp, '-', 'Color', gr, 'LineWidth', 1.2);
yline(0.863*I_FS, '--', 'Color', [.5 .5 .5]); yline(c_fp.corte, '-', 'Color', ro, 'LineWidth', 1.2);
text(2.1, 0.863*I_FS - 0.3, sprintf('I* maxima %.2f A', 0.863*I_FS), 'Color', [.4 .4 .4]);
text(2.1, c_fp.corte + 0.15, sprintf('corte del banco %.1f A', c_fp.corte), 'Color', ro);
grid on; xlim([-1 4]); ylim([min(0, min(ref_fp(t_fp*1e3 > t0_fp-1 & t_fp*1e3 < t0_fp+4))-0.3) c_fp.corte+0.6]);
xlabel('Tiempo desde el salto [ms]'); ylabel('Corriente [A]');
legend('I* pedida','medida, PI en la Pico 2 (media del periodo)','modelo con PI','Location','southeast');
print(gcf, fullfile(dirf_fp, 'limites_pi.png'), '-dpng', '-r150');
fprintf('salto a la I* maxima con mayor pico: segmento %d, comando %d, pico %.3f A\n', best_fp(2), best_fp(3), best_fp(1));
clear cp_fp zr_fp c_fp z_fp s_fp g_fp i_fp u_fp j_fp w_fp be_fp best_fp o_fp t0_fp
clear dir_fp reg_fp dirf_fp az ro gr ton_fp tef_fp t_obj t_ped tb sin_c tp con_c mdl_fp casos_fp k_fp t_fp im_fp ipi_fp ref_fp tt_fp tu_ iu_ ii_fp tv_ iv_ vv_fp sat_fp yl d_ ini_ fin_ hp_ hv_ hm_ q_ x1 x2

function y = media_per(ts, t, Ts)
[tu, iu] = unique(ts.Time); c = cumtrapz(tu, ts.Data(iu));
a = max(t - Ts/2, tu(1)); b = min(t + Ts/2, tu(end));
y = (interp1(tu,c,b) - interp1(tu,c,a)) ./ max(b - a, eps);
end
