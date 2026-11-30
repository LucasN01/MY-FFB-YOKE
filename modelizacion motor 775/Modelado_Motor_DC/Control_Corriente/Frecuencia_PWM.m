%% Eleccion de la frecuencia de PWM con la curva medida del BTS7960
% Simula Control_Corriente_FFB.slx (roll, rotor trabado, PWM conmutado, comando de prueba de
% Parametros_Control: escalones de plena escala, de 0,05 y 20 al azar) a 5, 10 y 20 kHz, con
% el driver ideal, con la curva medida sin compensar y compensada (y con la tabla de
% compensacion corrida +-1 us, por si el driver real difiere). El cruce del PI es fs/20.
% Tabla para la tesis y figuras driver_curva.png y frecuencia_pwm.png en
% tesis/figuras/control_corriente.
dir_fp = fileparts(mfilename('fullpath'));
m = 'Control_Corriente_FFB'; load_system(fullfile(dir_fp,[m '.slx']));
dirf = fullfile(dir_fp,'..','..','..','tesis','figuras','control_corriente');
casos_fp = {   % nombre, fs, usar_driver, usar_comp, desfase de la tabla (us)
    '20 kHz, driver ideal (diseno)',          20e3, 0, 0,  0
    '20 kHz, driver medido, sin compensar',   20e3, 1, 0,  0
    '20 kHz, driver medido, compensado',      20e3, 1, 1,  0
    '20 kHz, compensado, tabla +1 us',        20e3, 1, 1,  1
    '20 kHz, compensado, tabla -1 us',        20e3, 1, 1, -1
    '10 kHz, driver medido, sin compensar',   10e3, 1, 0,  0
    '10 kHz, driver medido, compensado',      10e3, 1, 1,  0
    '5 kHz, driver medido, sin compensar',     5e3, 1, 0,  0
    '5 kHz, driver medido, compensado',        5e3, 1, 1,  0};
fprintf('%-40s %8s %8s %10s %10s %10s\n','Caso','t5 peor','t5 medio','err fin A','err 0.25A','rizado pp');
res_fp = zeros(size(casos_fp,1),5); trazas_fp = cell(size(casos_fp,1),1);
for k = 1:size(casos_fp,1)
    clear eje; fs_pwm = casos_fp{k,2}; evalc('Parametros_Control');
    usar_driver = casos_fp{k,3}; usar_comp = casos_fp{k,4};
    if ~usar_driver, R = R_disenio; end
    if casos_fp{k,5} ~= 0   % tabla de compensacion corrida
        comp_desfase_us = casos_fp{k,5};
        [ton_, tef_] = driver_bts7960(fs); tc_ = ton_ + comp_desfase_us; tc_(1) = 0;
        comp_D_out = min([0, tc_(2:end)*1e-6*fs], 1); clear ton_ tef_ tc_
    end
    sim(m);
    [tp,tm,ef,ech,rz,tt,xm] = medir_fp(I_ref,I_real,Ts,Ts_cmd);
    res_fp(k,:) = [tp tm ef ech rz]; trazas_fp{k} = [tt xm];
    fprintf('%-40s %8.2f %8.2f %10.3f %10.3f %10.2f\n',casos_fp{k,1},tp,tm,ef,ech,rz);
end
clear fs_pwm; evalc('Parametros_Control');

%% Figura 1: curva del driver (puntos medidos por frecuencia y curva usada)
d_fp = readmatrix(fullfile(dir_fp,'..','..','registros','driver_bts7960_trabado_20261129.csv'),'NumHeaderLines',4);
[ton_, tef_] = driver_bts7960();
figure('Position',[50 50 760 460]); hold on; mk = {'o','s','^'}; ff = [5000 10000 20000];
for q = 1:3, s = d_fp(:,1) == ff(q); plot(d_fp(s,2), d_fp(s,6), mk{q}, 'MarkerSize',7, 'LineWidth',1.2); end
plot(ton_, tef_, 'k-', 'LineWidth',1.3); plot([0 25],[0 25],'k:');
grid on; xlabel('Pulso pedido t_{on} [\mus]'); ylabel('Pulso efectivo t_{ef} [\mus]');
legend('5 kHz','10 kHz','20 kHz','curva del modelo','sin perdida','Location','northwest');
print(gcf, fullfile(dirf,'driver_curva.png'), '-dpng', '-r150');

%% Figura 2: escalones chicos (0,25 A) a 20 kHz: ideal, medido sin compensar y compensado
figure('Position',[50 50 900 420]); hold on; col = {[0 0 0],[.8 .25 .1],[0 .35 .75]};
for q = 1:3
    plot(trazas_fp{q}(:,1)*1e3, trazas_fp{q}(:,2), 'Color', col{q}, 'LineWidth', 1.2);
end
stairs(I_ref.Time*1e3, I_ref.Data(:), 'k:', 'LineWidth', 1);
xlim([16 30]); ylim([-0.5 0.5]); grid on; xlabel('Tiempo [ms]'); ylabel('Corriente media [A]');
legend('driver ideal','driver medido, sin compensar','driver medido, compensado','I*','Location','southwest');
print(gcf, fullfile(dirf,'frecuencia_pwm.png'), '-dpng', '-r150');
clear ton_ tef_ d_fp mk ff s q col

function [tp,tm,ef,ech,rz,t,x] = medir_fp(r,i,Ts,Tc)
% Como Verificar_Control: corriente media de un periodo de PWM; tiempo hasta quedar en la
% banda max(5 % del salto, 0,15 A) en los saltos de mas de 0,4 A; error justo antes del
% comando siguiente (todos y solo los de |I*| = 0,25 A); rizado pico a pico en regimen.
t = (Ts/2:Ts/20:r.Time(end))'; [ti,u] = unique(i.Time);
xi = interp1(ti,i.Data(u),t,'linear','extrap'); x = movmean(xi,20);
rd = r.Data(:); T = []; E = []; Ech = []; RZ = []; ant = 0;
for j = 1:floor(r.Time(end)/Tc+1e-6)
    ref = rd(find(r.Time<=(j-.5)*Tc,1,'last')); q = t>=(j-1)*Tc & t<j*Tc-Ts;
    tt = t(q)-(j-1)*Tc; y = x(q);
    e = abs(mean(y(tt>Tc-5*Ts))-ref); E(end+1) = e; %#ok<AGROW>
    if abs(abs(ref)-0.25) < 0.01, Ech(end+1) = e; end %#ok<AGROW>
    w = xi(q); w = w(tt > Tc/2); if ~isempty(w), RZ(end+1) = max(w)-min(w); end %#ok<AGROW>
    if abs(ref-ant)>.4
        b = find(abs(y-ref)>max(.05*abs(ref-ant),.15),1,'last'); if isempty(b), b = 1; end
        T(end+1) = tt(b)*1e3; %#ok<AGROW>
    end
    ant = ref;
end
tp = max(T); tm = mean(T); ef = max(E); ech = max(Ech); rz = max(RZ);
end
