%% Analisis en regimen de un barrido de duty (Capturar_Barrido.m)
% Con la tension medida en bornes y la velocidad del tacometro de cada duty:
%   - Ke: pendiente de (v - R_motor*I) en funcion de omega (ecuacion electrica en regimen);
%   - Tc y B: ordenada y pendiente de Kt*I en funcion de omega (ecuacion mecanica en
%     regimen, Kt = Ke);
%   - J: ajuste de omega(t) = wf*(1 - exp(-t/tau)) a los puntos del tacometro de todos los
%     escalones de cada duty (indicativo: la tension del arranque no es un escalon ideal;
%     el valor final de J sale de Ajuste_Modelo_Captura.m).
% Correr desde Modelado_Motor_DC/Modelizacion. Las figuras se guardan en registros/capturas.
% Velocidad: tacometro (puntos entre flancos) o AS5600 (curva continua, ya pasada al eje
% del motor con relacion_as5600). Con reductora la velocidad es la del eje del motor, de
% modo que Ke, Tc, B y J quedan referidos a ese eje (Tc y J son los del conjunto).

Parametros_Motor_FFB          % R_motor, L, J, B, Tc (valores de comparacion)

archivo_barrido = '';         % '' = el barrido mas reciente
t_regimen = 0.4;              % s: desde aca se considera regimen permanente
velocidad = 'auto';           % 'auto' (AS5600 si la captura lo tiene), 'tacometro' o 'as5600'
Ke_fijo   = [];               % [] = Ke sale del regimen; un valor = se usa ese (motor ya medido)
% Caracterizar_Motor.m fija estas opciones (appdata 'analisis_cfg')
cfga_ = getappdata(0, 'analisis_cfg');
if ~isempty(cfga_)
    for f_ = fieldnames(cfga_)', eval([f_{1} ' = cfga_.(f_{1});']); end
end

%% Lectura
carp = carpeta_capturas();    % registros/capturas (ROLL) o capturas_<motor>
if isempty(archivo_barrido)
    lb = [dir(fullfile(carp, 'barrido_*.mat')); dir(fullfile(carp, 'reg', 'barrido_*.mat'))];
    if isempty(lb), error('No hay barridos en %s.', carp); end
    [~, k] = max([lb.datenum]); archivo_barrido = fullfile(lb(k).folder, lb(k).name);
end
Sb = load(archivo_barrido); archivos = Sb.archivos;
fprintf('Barrido %s: %d capturas\n', archivo_barrido, numel(archivos));
n = numel(archivos);
res = struct('archivo', archivos(:), 'duty', NaN, 'v', NaN, 'I', NaN, 'w', NaN, 'w_desv', NaN, ...
             'npuntos', 0, 'tau', NaN, 'wf', NaN, 'Rs', NaN, 'fuente', '');
for k = 1:n
    f = fullfile(carp, archivos{k}); if ~isfile(f), f = fullfile(carp, 'reg', archivos{k}); end
    S = load(f, 'cap'); c = S.cap;
    if ~(isfield(c, 'tension_en_bornes') && c.tension_en_bornes)
        warning('%s no tiene la tension medida en bornes: Ke saldria afectado por el driver.', archivos{k});
    end
    s = c.t > t_regimen;
    if nnz(s) < 5
        error('%s dura %.0f ms: no llega a t_regimen = %.0f ms.', archivos{k}, c.t(end)*1e3, t_regimen*1e3);
    end
    res(k).duty = c.duty; res(k).v = mean(c.v(s)); res(k).I = mean(c.i(s));
    usa5_ = isfield(c, 'w_as5600') && ~isempty(c.w_as5600);
    if strcmp(velocidad, 'tacometro'), usa5_ = false; end
    if strcmp(velocidad, 'as5600') && ~usa5_
        error('%s no tiene velocidad del AS5600.', archivos{k});
    end
    if usa5_
        % curva del AS5600 (promedio de los escalones), ya en el eje del motor
        tt = c.t(c.t > 0); ww = c.w_as5600(c.t > 0);
        res(k).w = mean(c.w_as5600(s)); res(k).w_desv = std(c.w_as5600(s));
        res(k).npuntos = nnz(~isnan(ww));
        wa_ = c.w_as5600(s);
    else
        m = c.taco_t > t_regimen;
        res(k).w = mean(c.taco_rpm(m))*pi/30; res(k).w_desv = std(c.taco_rpm(m))*pi/30;
        res(k).npuntos = numel(c.taco_t);
        tt = c.taco_t(:); ww = c.taco_rpm(:)*pi/30;   % todos los escalones juntos
        wa_ = c.taco_rpm(m)*pi/30;
    end
    res(k).fuente = ternario(usa5_, 'AS5600', 'tacometro');
    % Regimen: la velocidad no tiene que seguir subiendo dentro de la ventana. Con
    % reductora la inercia es mayor y el arranque mas lento: si avisa, capturar con N mayor.
    h_ = floor(numel(wa_)/2);
    if h_ >= 2 && abs(mean(wa_(h_+1:end))/mean(wa_(1:h_)) - 1) > 0.03
        warning(['%g %%: la velocidad cambia mas de 3 %% dentro de la ventana de regimen (desde ' ...
                 '%.0f ms): no llego al regimen. Repetir con N mayor (ventana mas larga).'], ...
                 c.duty, t_regimen*1e3);
    end
    % constante de tiempo de la velocidad
    modelo = @(p, t) p(1)*(1 - exp(-t/p(2)));
    % valor inicial de tau: primer cruce del 63 % (con reductora es varias veces el del motor solo)
    k63_ = find(ww >= 0.632*res(k).w, 1); tau0_ = 0.015;
    if ~isempty(k63_) && tt(k63_) > 0, tau0_ = tt(k63_); end
    ok_ = ~isnan(ww);
    p = fminsearch(@(p) sum((modelo(p, tt(ok_)) - ww(ok_)).^2), [res(k).w, tau0_]);
    res(k).wf = p(1); res(k).tau = p(2);
    % Caida de la alimentacion con la corriente (fuente + driver): durante el arranque la
    % tension en bornes baja cuando sube la corriente; la pendiente -dv/di actua como una
    % resistencia en serie Rs que alarga la constante de tiempo: tau = J*(R+Rs)/(Ke*Kt).
    ma = c.t > 0.004 & c.t < 0.15;
    pr = polyfit(c.i(ma), c.v(ma), 1); res(k).Rs = max(-pr(1), 0);
    res(k).cap = c;
end
[~, o] = sort([res.duty]); res = res(o);

%% Regresiones en regimen
w = [res.w]'; I = [res.I]'; v = [res.v]';
pk = polyfit(w, v - R_motor*I, 1);              % Ke y caida fija (escobillas)
Ke_med = pk(1); Vesc = pk(2);
Ke0 = w \ (v - R_motor*I);                       % Ke forzando ordenada cero
Ke_m = Ke_med;
if ~isempty(Ke_fijo)
    % Motor ya medido: Ke no cambia con la reductora. El Ke de este barrido sirve de
    % control de la relacion: si la velocidad del motor sale de w_salida*N con un N
    % equivocado, Ke_barrido/Ke_fijo = N_real/N_usado.
    Ke_m = Ke_fijo;
end
pf = polyfit(w, Ke_m*I, 1);                      % B y Tc
B_m = pf(1); Tc_m = pf(2);
rk = corrcoef(w, v - R_motor*I); rf = corrcoef(w, Ke_m*I);
tau_m = [res.tau]'; Rt = R_motor + [res.Rs]';
J_m = tau_m.*(Ke_m^2 + Rt*B_m)./Rt;

fprintf('\n duty  V bornes   I [A]   taco [rpm]  desv  puntos  tau [ms]  Rs [ohm]  J [kg.m2]\n');
for k = 1:numel(res)
    fprintf('%4g %%  %6.2f V  %6.3f   %7.0f    %4.0f   %4d    %5.1f     %5.3f    %.2e\n', res(k).duty, ...
        res(k).v, res(k).I, res(k).w*30/pi, res(k).w_desv*30/pi, res(k).npuntos, ...
        res(k).tau*1e3, res(k).Rs, J_m(k));
end
fprintf('\nKe del barrido = %.5f V.s/rad (R2 %.5f), caida fija %.3f V | forzando ordenada 0: Ke = %.5f\n', ...
        Ke_med, rk(1,2)^2, Vesc, Ke0);
if ~isempty(Ke_fijo)
    fprintf(['Ke fijo (motor solo) = %.5f: Tc, B y J se calculan con este. Ke_barrido/Ke_fijo = %.3f ' ...
             '(si la velocidad sale de la relacion, N real = %.3f * N usado)\n'], ...
             Ke_fijo, Ke_med/Ke_fijo, Ke_med/Ke_fijo);
    if abs(Ke_med/Ke_fijo - 1) > 0.03
        warning(['El Ke del barrido difiere %.1f %% del medido con el motor solo: revisar la relacion N ' ...
                 '(relacion_as5600) o la medicion de velocidad antes de aceptar J, Tc y B.'], ...
                 100*(Ke_med/Ke_fijo - 1));
    end
end
fprintf('Rozamiento: Tc = %.2e N.m (%.3f A), B = %.2e N.m.s/rad (R2 %.3f)\n', Tc_m, Tc_m/Ke_m, ...
        B_m, rf(1,2)^2);
fprintf('J (constante de tiempo del tacometro): media %.2e, desvio %.2e kg.m2\n', mean(J_m), std(J_m));
fprintf('Valores actuales del modelo: Ke %.4f, Tc %.2e, B %.2e, J %.2e\n', Ka, Tc, B, J);
barrido = struct('archivo', archivo_barrido, 'res', rmfield(res, 'cap'), 'Ke', Ke_m, ...
    'Ke_medido', Ke_med, 'Ke_fijo', Ke_fijo, 'Vesc', Vesc, 'Ke0', Ke0, 'Tc', Tc_m, 'B', B_m, ...
    'J', J_m, 'R_motor', R_motor, 't_regimen', t_regimen);
[~, base_] = fileparts(archivo_barrido);
save(fullfile(carp, ['analisis_' base_ '.mat']), 'barrido');

%% Figuras
f1 = figure('Name', 'Ke y rozamiento', 'Position', [50 50 1000 420]);
subplot(1,2,1)
plot(w*30/pi, v - R_motor*I, 'o', w*30/pi, polyval(pk, w), '-'); grid on
xlabel('Velocidad del motor [rpm]'); ylabel('v - R_{motor} I [V]')
title(sprintf('K_e = %.4f V s/rad', Ke_med)); legend('medido (cada duty)', 'recta ajustada', 'Location', 'northwest')
subplot(1,2,2)
plot(w*30/pi, Ke_m*I*1e3, 'o', w*30/pi, polyval(pf, w)*1e3, '-'); grid on
xlabel('Velocidad del motor [rpm]'); ylabel('K_t I [mN m]')
title(sprintf('\\tau_c = %.2f mN m,  B = %.2e N m s/rad', Tc_m*1e3, B_m))
legend('medido (cada duty)', 'recta ajustada', 'Location', 'northwest')
set(findall(f1, 'Type', 'axes'), 'Toolbar', []);    % sin la barra de herramientas
exportgraphics(f1, fullfile(carp, ['ke_rozamiento_' base_ '.png']), 'Resolution', 130);

f2 = figure('Name', 'Aceleracion', 'Position', [80 80 1000 450]); hold on
col = lines(numel(res));
for k = 1:numel(res)
    c = res(k).cap; tt = linspace(0, c.t(end), 300);
    if strcmp(res(k).fuente, 'AS5600')
        plot(c.t*1e3, c.w_as5600*30/pi, '.', 'Color', col(k,:), 'MarkerSize', 4);
    else
        plot(c.taco_t*1e3, c.taco_rpm, '.', 'Color', col(k,:));
    end
    plot(tt*1e3, res(k).wf*(1 - exp(-tt/res(k).tau))*30/pi, '-', 'Color', col(k,:), 'LineWidth', 1.2);
end
hold off; grid on; xlim([0 1e3*min(c.t(end), max(0.3, 5*max([res.tau])))]); xlabel('t [ms]'); ylabel('Velocidad [rpm]')
leg = arrayfun(@(r) {sprintf('%g %%: %s', r.duty, r.fuente), sprintf('%g %%: \\tau = %.1f ms', r.duty, r.tau*1e3)}, res, 'uni', 0);
legend([leg{:}], 'Location', 'southeast')
title('Velocidad medida de cada duty y ajuste de primer orden')
set(findall(f2, 'Type', 'axes'), 'Toolbar', []);
exportgraphics(f2, fullfile(carp, ['aceleracion_' base_ '.png']), 'Resolution', 130);
fprintf('Figuras y resultados guardados en %s\n', carp);

function r = ternario(c, a, b)
if c, r = a; else, r = b; end
end
