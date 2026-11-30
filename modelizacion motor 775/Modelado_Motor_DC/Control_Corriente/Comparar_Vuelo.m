%% Compara la corriente medida en el banco con Control_Corriente_Medicion.slx
% Para cada segmento de la captura (Capturar_Vuelo):
%   1) "medida"        : corriente del ACS712 con el ciclo de trabajo en lazo abierto.
%   2) "modelo abierto": el modelo con el MISMO ciclo y la Vbus medida -> valida R, L (y en
%                        vacio Ke, J, B, Tc). Si difiere mucho, el modelo no representa al motor.
%   3) "modelo con PI" : el mismo vuelo con el lazo de corriente disenado -> prediccion.
% Para cada comando con un salto de I* de 0,3 A o mas se mide el tiempo hasta quedar dentro
% de la banda max(5 % del salto, 0,15 A) de: (a) la corriente pedida I* y (b) el valor al que
% llega la propia corriente al final de los 2 ms (velocidad electrica del motor).
% Par estimado en el eje del motor: T = Kt*I (sin reductora; con el eje trabado es el par
% que hace el motor; en vacio se va en acelerar el rotor).
%
% Opciones (struct cmpv, antes de correrlo):
%   cmpv.archivo    .mat de la captura ('' = la mas reciente)
%   cmpv.segmentos  segmentos a comparar ([] = todos)
%   cmpv.con_PI     true = simular tambien el PI
%   cmpv.graficar   segmento que se grafica (0 = ninguno)
%   cmpv.ajustes    texto que se ejecuta despues de cargar los parametros, para probar
%                   cambios en el modelo, por ejemplo 'R = 0.95; L = 0.55e-3;' o
%                   'usar_conmutado = 0;' (tension promediada: mucho mas rapido)
%   cmpv.v_medida   true = el modelo en lazo abierto recibe la tension en bornes que midio A1
%                   (en los comandos donde la hay) en lugar de la curva del driver: separa el
%                   error del modelo del motor del error del modelo del driver

if ~exist('cmpv','var') || ~isstruct(cmpv), cmpv = struct(); end
d_cv = struct('archivo','', 'segmentos',[], 'con_PI',true, 'graficar',1, 'ajustes','', 'v_medida',false);
for f_cv = fieldnames(d_cv)', if ~isfield(cmpv,f_cv{1}), cmpv.(f_cv{1}) = d_cv.(f_cv{1}); end, end
mdl_cv = 'Control_Corriente_Medicion';
dir_cv = fileparts(mfilename('fullpath'));
if ~isfile(fullfile(dir_cv,[mdl_cv '.slx'])), Crear_Modelo_Medicion; end
load_system(fullfile(dir_cv,[mdl_cv '.slx']));

archivo_vuelo = cmpv.archivo; segmento = 1; usar_banco = 1;
evalc('Parametros_Medicion');
if ~hay_medicion, error('No hay capturas en registros/capturas_vuelo: correr Capturar_Vuelo primero.'); end
cap_cv = load(archivo_vuelo,'cap'); cap_cv = cap_cv.cap;
segs_cv = cmpv.segmentos; if isempty(segs_cv), segs_cv = 1:numel(cap_cv.seg); end

res_cv = struct([]);
for s_cv = segs_cv
    segmento = s_cv;
    usar_banco = 1; evalc('Parametros_Medicion'); eval(cmpv.ajustes);
    if cmpv.v_medida && isfield(cap_cv.seg, 'v_bornes')
        % ciclo efectivo: el medido donde lo hay; si no, el de la curva del driver
        de_cv = sign(duty_ws(:,2)) .* interp1(drv_D_on, drv_D_ef, min(abs(duty_ws(:,2)), drv_D_on(end)));
        vb_cv = cap_cv.seg(s_cv).v_bornes; n_ = min(numel(vb_cv), numel(de_cv)); ok_ = ~isnan(vb_cv(1:n_));
        de_cv(ok_) = vb_cv(ok_) / Vbus;
        duty_ws(:,2) = de_cv; usar_driver = 0;
    end
    sim(mdl_cv);
    tg_cv = imed_ws(:,1); ref_cv = cmd_ws(:,2) * I_FS;
    r_cv.seg = s_cv; r_cv.t = tg_cv; r_cv.ref = ref_cv;
    r_cv.i_med = imed_ws(:,2);
    r_cv.i_abierto = media_periodo(I_real, tg_cv, Ts);
    % Tension media en bornes por comando: la medida con A1 donde la hay; si no, la que da la
    % curva del driver para el pulso enviado
    v_cv = sign(duty_ws(:,2)) .* interp1(drv_D_on, drv_D_ef, min(abs(duty_ws(:,2)), drv_D_on(end))) * Vbus;
    if isfield(cap_cv.seg, 'v_bornes')
        vb_cv = cap_cv.seg(s_cv).v_bornes; n_ = min(numel(vb_cv), numel(v_cv)); ok_ = ~isnan(vb_cv(1:n_));
        v_cv(ok_) = vb_cv(ok_);
    end
    r_cv.v = v_cv;
    r_cv.npc = round(Ts_cmd / cap_cv.dt); r_cv.dt = cap_cv.dt;
    if modo_pi
        % captura con el PI en el banco: la simulacion de arriba ya fue con el PI
        % (Parametros_Medicion pone usar_banco = 0); no hay lazo abierto que comparar
        r_cv.i_PI = r_cv.i_abierto; r_cv.i_abierto = nan(size(tg_cv));
    elseif cmpv.con_PI
        usar_banco = 0; evalc('Parametros_Medicion'); eval(cmpv.ajustes); sim(mdl_cv);
        r_cv.i_PI = media_periodo(I_real, tg_cv, Ts);
    else
        r_cv.i_PI = nan(size(tg_cv));
    end
    r_cv.m_med     = llegadas(r_cv.i_med,     ref_cv, r_cv.npc, r_cv.dt);
    r_cv.m_abierto = llegadas(r_cv.i_abierto, ref_cv, r_cv.npc, r_cv.dt);
    r_cv.m_PI      = llegadas(r_cv.i_PI,      ref_cv, r_cv.npc, r_cv.dt);
    q_cv = ~isnan(r_cv.i_med) & tg_cv >= 2*Ts_cmd;
    if modo_pi, i_cmp_ = r_cv.i_PI; else, i_cmp_ = r_cv.i_abierto; end
    r_cv.e_rms = sqrt(mean((r_cv.i_med(q_cv) - i_cmp_(q_cv)).^2));
    if isfield(cap_cv.seg, 'tarde'), r_cv.tarde = cap_cv.seg(s_cv).tarde; r_cv.holgura_us = cap_cv.seg(s_cv).holgura_us; end
    r_cv.Vbus = Vbus; r_cv.Km = Km;
    if isempty(res_cv), res_cv = r_cv; else, res_cv(end+1) = r_cv; end %#ok<SAGROW>
end
usar_banco = 1;
if signo_i < 0
    fprintf('\nAVISO: el ACS712 mide con el signo opuesto al del comando: se invirtio la corriente medida.\n');
end

%% Resumen
fprintf('\n%s (%s, %s, I_FS %.1f A, R usada para el ciclo %.3f ohm)\n', archivo_vuelo, cap_cv.eje, ...
    cap_cv.condicion, cap_cv.I_FS, cap_cv.R_mapeo);
fprintf('Saltos evaluados: %d. Banda: max(5 %% del salto, 0,15 A). Tiempos en ms; "no" = no entra en 2 ms.\n', ...
    sum(arrayfun(@(r) numel(r.m_med.t_ref), res_cv)));
fprintf('%-16s %18s %12s %12s %16s %14s %13s\n','', 'llega a I* en 2ms','t I* medio','t I* peor','t final propio','err final A','rms vs I* A');
if modo_pi
    nom_cv = {'medida con PI','modelo abierto','modelo con PI'};
    fprintf('PI en el banco: Kp %.3f V/A, Ki %.0f V/(A s), salida limitada a %.2f V; calculo tarde en %d periodos, holgura minima %.1f us\n', ...
        cap_cv.Kp, cap_cv.Ki, cap_cv.vmax_V, sum([res_cv.tarde]), min([res_cv.holgura_us]));
    if isfield(cap_cv.seg, 'tarde_sat')
        fprintf('  de los periodos tarde, %g con la salida saturada; saturada en %g periodos; holgura minima sin saturar %.1f us\n', ...
            sum([cap_cv.seg(segs_cv).tarde_sat]), sum([cap_cv.seg(segs_cv).periodos_sat]), min([cap_cv.seg(segs_cv).holgura_libre_us]));
    end
else
    nom_cv = {'medida','modelo abierto','modelo con PI'};
end
cam_cv = {'m_med','m_abierto','m_PI'};
for k_cv = 1:3
    if k_cv == 3 && ~cmpv.con_PI && ~modo_pi, continue; end
    if k_cv == 2 && modo_pi, continue; end
    M_cv = [res_cv.(cam_cv{k_cv})];
    tr_ = [M_cv.t_ref]; tf_ = [M_cv.t_fin]; ef_ = [M_cv.err_fin];
    er_ = [M_cv.rms];
    fprintf('%-16s %17.0f%% %12.2f %12s %16.2f %14.3f %13.3f\n', nom_cv{k_cv}, 100*mean(~isnan(tr_)), ...
        mean(tr_,'omitnan'), peor(tr_), mean(tf_,'omitnan'), mean(abs(ef_),'omitnan'), sqrt(mean(er_.^2)));
end
fprintf('Error rms medida - %s: %s A (por segmento)\n', ternario(modo_pi,'modelo con PI','modelo abierto'), sprintf('%.3f ', [res_cv.e_rms]));
fprintf('Par en el eje del motor (Kt = %.4f N m/A): pico medido %.3f N m\n', Km, ...
    Km*max(arrayfun(@(r) max(abs(r.i_med)), res_cv)));
if isfield(cap_cv.seg, 'v_bornes')
    % A1 en bornes: tension media real frente a la buscada (D efectivo pedido * Vbus). Con la
    % compensacion deberia dar ~1; sin compensar muestra cuanto pierde el driver.
    vb_ = abs(vertcat(cap_cv.seg(segs_cv).v_bornes));
    if isfield(cap_cv.seg, 'duty_obj'), dv_ = abs(vertcat(cap_cv.seg(segs_cv).duty_obj));
    else, dv_ = abs(vertcat(cap_cv.seg(segs_cv).duty)); end
    vv_ = arrayfun(@(s) s.vbus_med*ones(numel(s.v_bornes),1), cap_cv.seg(segs_cv), 'UniformOutput', false);
    vv_ = vertcat(vv_{:}); dv_ = dv_(1:numel(vb_)); ok_ = dv_ > 0.01 & ~isnan(vb_);
    if any(ok_)
        fprintf('Tension en bornes medida / buscada en %d comandos: %.3f (diferencia media %.2f V con %.2f V buscados)\n', ...
            sum(ok_), sum(vb_(ok_))/sum(dv_(ok_).*vv_(ok_)), mean(dv_(ok_).*vv_(ok_) - vb_(ok_)), mean(dv_(ok_).*vv_(ok_)));
    end
    clear vb_ dv_ vv_ ok_
end

% Estimacion de R y L con el eje trabado: se ajusta la respuesta de primer orden
% i[k+1] = a i[k] + (1-a)/R v[k] (v constante en cada 0,1 ms) a toda la medida (error de
% salida: el ruido del ACS712 no sesga el resultado, como si pasa con minimos cuadrados
% sobre i[k]). Incluye la resistencia del BTS7960, el ACS712 y los cables.
if strcmp(cap_cv.condicion,'trabado') && ~modo_pi
    V_cv = {}; I_cv = {};
    for r_ = res_cv
        V_cv{end+1} = interp1([0; (1:numel(r_.v))'*Ts_cmd], [r_.v; r_.v(end)], r_.t, 'previous'); %#ok<SAGROW>
        I_cv{end+1} = r_.i_med; %#ok<SAGROW>
    end
    x_cv = fminsearch(@(x) costo_RL(x, V_cv, I_cv, cap_cv.dt), [log(R) log(L)], optimset('Display','off'));
    R_est = exp(x_cv(1)); L_est = exp(x_cv(2));
    fprintf('Estimacion con la medida: R = %.3f ohm (modelo %.3f), L = %.0f uH (modelo %.0f), tau = %.2f ms\n', ...
        R_est, R, L_est*1e6, L*1e6, L_est/R_est*1e3);
    if abs(R_est/R-1) > 0.1 || abs(L_est/L-1) > 0.2
        fprintf('  -> difiere del modelo: probar cmpv.ajustes = ''R = %.3f; L = %.2e;'' y volver a correr.\n', R_est, L_est);
    end
end

%% Grafico de un segmento
if cmpv.graficar > 0 && any(segs_cv == cmpv.graficar)
    r_ = res_cv(segs_cv == cmpv.graficar); tm_ = r_.t*1e3;
    figure('Name','Banco: corriente medida y simulada','Position',[60 60 1100 750]);
    subplot(3,1,1); stairs(tm_, interp1((0:numel(r_.ref)-1)'*Ts_cmd*1e3, r_.ref, tm_, 'previous','extrap'), 'k'); hold on
    plot(tm_, r_.i_med, 'b.-', tm_, r_.i_abierto, 'r', tm_, r_.i_PI, 'g'); grid on
    if modo_pi, lg_ = {'I* pedida','medida con PI (Pro Micro)','','modelo con PI'}; else, lg_ = {'I* pedida','medida ACS712','modelo, lazo abierto','modelo con PI'}; end
    ylabel('A'); legend(lg_,'Location','best');
    title(sprintf('%s, %s, segmento %d', cap_cv.eje, cap_cv.condicion, r_.seg));
    subplot(3,1,2); stairs((0:numel(r_.v)-1)*Ts_cmd*1e3, r_.v); grid on;
    if modo_pi, ylabel('V media por comando (PI)'); else, ylabel('V motor (banco)'); end
    if modo_pi, im_ = r_.i_PI; else, im_ = r_.i_abierto; end
    subplot(3,1,3); plot(tm_, Km*r_.i_med, 'b', tm_, Km*im_, 'r'); grid on
    ylabel('N m (eje motor)'); xlabel('ms'); legend('Kt*I medida','Kt*I modelo','Location','best');
    [p_cv, n_cv] = fileparts(archivo_vuelo);
    saveas(gcf, fullfile(p_cv, [n_cv '_seg' num2str(r_.seg) '.png']));
end
comparacion_vuelo = res_cv;
save(strrep(archivo_vuelo, '.mat', '_comparacion.mat'), 'comparacion_vuelo');
clear d_cv f_cv dir_cv s_cv tg_cv ref_cv r_cv q_cv k_cv M_cv tr_ tf_ ef_ er_ nom_cv cam_cv V_cv I_cv x_cv r_ tm_ p_cv n_cv

function r = ternario(c, a, b)
if c, r = a; else, r = b; end
end

function y = media_periodo(ts, t, Ts)
% Corriente media de un periodo de PWM centrado en cada t (lo que mide el banco en la mitad
% del encendido)
[tu, iu] = unique(ts.Time); x = ts.Data(iu); c = cumtrapz(tu, x);
a = max(t - Ts/2, tu(1)); b = min(t + Ts/2, tu(end));
y = (interp1(tu,c,b) - interp1(tu,c,a)) ./ max(b - a, eps);
end

function m = llegadas(i, ref, npc, dt)
% Por comando (npc muestras de dt): tiempo hasta quedar en la banda de I* y de su propio
% valor final; error medio del ultimo 15 % de las muestras respecto de I*.
n = min(floor(numel(i)/npc), numel(ref)); m.t_ref = []; m.t_fin = []; m.err_fin = []; m.rms = NaN;
if all(isnan(i)), return; end
rr = repelem(ref(1:n), npc); m.rms = sqrt(mean((i(npc+1:npc*n) - rr(npc+1:end)).^2));   % sin el comando 0
nf = max(1, round(0.15*npc));
for j = 1:n-1                                  % j = 0 es el primer comando (siempre 0)
    w = i(npc*j + (1:npc)); r = ref(j+1); r0 = ref(j);
    if abs(r - r0) < 0.3, continue; end
    m.t_ref(end+1) = t_banda(w, r, max(0.05*abs(r - r0), 0.15), dt);
    fin = mean(w(end-nf+1:end));
    m.t_fin(end+1) = t_banda(w, fin, max(0.05*abs(fin - w(1)), 0.15), dt);
    m.err_fin(end+1) = fin - r;
end
end

function e = costo_RL(x, V, I, dt)
R = exp(x(1)); a = exp(-dt*R/exp(x(2))); b = (1 - a)/R; e = 0;
for s = 1:numel(V)
    y = filter([0 b], [1 -a], V{s}) + I{s}(1)*a.^(0:numel(V{s})-1)';   % y(1) = i inicial
    e = e + sum((I{s} - y).^2);
end
end

function t = t_banda(w, r, banda, dt)
fuera = find(abs(w - r) > banda, 1, 'last');
if isempty(fuera), t = 0; elseif fuera == numel(w), t = NaN; else, t = fuera * dt * 1e3; end
end

function s = peor(t)
if any(isnan(t)), s = 'no'; elseif isempty(t), s = '-'; else, s = sprintf('%.2f', max(t)); end
end
