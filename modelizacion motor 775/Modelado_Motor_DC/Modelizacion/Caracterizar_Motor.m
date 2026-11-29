%% Caracterizacion de un motor DC 775, solo o con la reductora montada
% Motor solo (cm.reductora = false): el mismo camino que se hizo con el de ROLL:
%   1. parte de los parametros INICIALES (los medidos al principio, antes de pulir);
%   2. captura un barrido de escalones en vacio a varios duty (Capturar_Barrido.m);
%   3. en regimen saca Ke, Tc y B (Analizar_Barrido.m);
%   4. con Ke, Tc y B fijos ajusta R_motor y J con fmincon (Ajuste_Modelo_Captura.m);
%   5. dibuja medicion contra modelo y guarda los parametros finales.
% Con reductora (cm.reductora = true), version corta (~10 min de captura):
%   - R, L y Ke = Kt son del motor y NO cambian: se toman del motor solo (ROLL: de
%     Parametros_Motor_FFB.m; PITCH: de parametros_PITCH.mat si ya se caracterizo).
%   - El barrido da Tc y B del conjunto (con Ke fijo) y una J inicial; fmincon ajusta solo J.
%   - El Ke que sale del barrido se compara con el del motor solo: si difieren, la
%     relacion N o la medicion de velocidad estan mal (Analizar_Barrido avisa).
%   - Todo queda referido al eje del motor (lo que usa el modelo); al final se informan
%     tambien la inercia agregada vista en el eje de salida y la corriente de rozamiento.
%   Si el motor no tiene caracterizacion previa (PITCH sin parametros_PITCH.mat), se
%   parte de los de ROLL y Ke y R quedan libres.
% Las capturas y resultados de cada caso van a su propia carpeta (carpeta_capturas.m):
%   ROLL -> registros/capturas, PITCH -> registros/capturas_pitch,
%   con reductora -> registros/capturas_roll_reductora, capturas_pitch_reductora.
% Los parametros finales quedan en <carpeta>/parametros_<NOMBRE>.mat (NOMBRE = ROLL,
% PITCH, ROLL_REDUCTORA o PITCH_REDUCTORA); para simular ese caso, poner
% motor = '<NOMBRE>' en Parametros_Motor_FFB.m. Comparar_Motor_Modelo.m compara cada
% motor con su propio modelo y permite pulirlo con capturas nuevas.
%
% Antes de correrlo:
%   - sketch captura_escalon.ino cargado en el Pro Micro (monitor serie del IDE cerrado);
%     con cm.velocidad = 'as5600', cargado con USAR_AS5600 1;
%   - divisor de tension en M+ con 0,1 uF en A1;
%   - velocidad: tacometro LM393 en el pin 4 con su disco en el eje del MOTOR, o AS5600
%     (SDA pin 2, SCL pin 3) con el iman en el eje de salida o en el del motor;
%   - fuente de 24 V y 20 A, eje LIBRE y sin carga (con reductora: el eje de salida libre,
%     sin el mando ni los topes del yoke); primero el USB y despues la fuente.
% Correr desde la carpeta Modelado_Motor_DC/Modelizacion.

%% 1. Configuracion
cm.motor     = 'ROLL';   % 'ROLL' o 'PITCH'
cm.reductora = true;     % true: con la reductora montada; false: motor solo
cm.N         = 13.7;     % vueltas del motor por vuelta de salida (roll 13.7, pitch 19.2)
cm.velocidad = 'as5600'; % 'as5600' o 'tacometro' (el disco tiene que estar en el eje del motor)
cm.iman_en_salida = true;% AS5600: true = iman en el eje de salida; false = en el eje del motor
cm.puerto    = 'COM9';   % puerto del Pro Micro (serialportlist para verlo)

% Parametros INICIALES del motor solo. Son los que se midieron al principio en ROLL, antes
% de pulir con las capturas (multimetro, LCR, taladro, Ensayos 3 y 5). Si el motor nuevo se
% mide con esos mismos ensayos, reemplazarlos aca por sus valores. El ajuste busca R y J
% dentro de +/-30 % de estos valores, de modo que conviene que esten cerca.
% Con reductora no se usan: se parte de los parametros finales del motor solo.
cm.p0.R_motor = 0.787;     % ohm: v/i con fuente continua a ~1 A, en bornes
cm.p0.R       = 0.869;     % ohm: circuito con el BTS7960 (solo para tension = duty*B+)
cm.p0.L       = 0.50e-3;   % H: LCR a 10 kHz (queda fija: no se ajusta)
cm.p0.Ka      = 0.0222;    % V.s/rad = N.m/A (Ke = Kt)
cm.p0.J       = 8.06e-6;   % kg.m2
cm.p0.B       = 1.76e-6;   % N.m.s/rad
cm.p0.Tc      = 6.0e-3;    % N.m

% Pasos a ejecutar. Para repetir solo el analisis de un barrido ya capturado, poner
% capturar = false (se usa el barrido mas reciente de la carpeta del caso).
cm.pasos.capturar = true;
cm.pasos.analizar = true;
cm.pasos.ajustar  = true;
cm.pasos.figuras  = true;

% Barrido. Motor solo: los mismos valores que se usaron con ROLL (~15 min).
% Con reductora: 10 escalones por duty (~8 min); la reductora suma rozamiento, y en
% regimen la corriente es mayor, pero la velocidad del eje de salida es N veces menor.
if cm.reductora
    cm.barrido.duties = [20 30 40 50];
    cm.barrido.reps   = 10;
    cm.barrido.N      = 25;          % AS5600: 250 muestras -> 625 ms; tacometro: 400 -> 1 s
    cm.barrido.espera = 4;           % s: con mas inercia tarda mas en detenerse
    cm.barrido.pausa  = 30;
else
    cm.barrido.duties = [20 30 40 50];  % %; en vacio a 24 V no pasar de 50
    cm.barrido.reps   = 50;             % escalones por duty (1 a 100)
    cm.barrido.N      = 20;             % ventana de 800 ms
    cm.barrido.espera = 3;              % s entre escalones
    cm.barrido.pausa  = 60;             % s entre duties
end

%% 2. Preparacion
cm.motor = upper(cm.motor);
cm.nombre = cm.motor;
if cm.reductora, cm.nombre = [cm.motor '_REDUCTORA']; end
cm.usar_as5600 = strcmpi(cm.velocidad, 'as5600');
cm.usar_tacometro = strcmpi(cm.velocidad, 'tacometro');
if ~cm.usar_as5600 && ~cm.usar_tacometro
    error('cm.velocidad tiene que ser ''as5600'' o ''tacometro''.');
end
cm.relacion_as5600 = 1;
if cm.usar_as5600 && cm.reductora && cm.iman_en_salida, cm.relacion_as5600 = cm.N; end
if ~cm.reductora, cm.N = 1; end
% Ventana de regimen: el ultimo tramo de la captura (el sketch guarda 20 muestras previas)
n_muestras_ = 400; if cm.usar_as5600, n_muestras_ = 250; end
t_post_ = (n_muestras_ - 20)*cm.barrido.N*1e-4;
cm.t_regimen = min(0.4, 0.65*t_post_);
cm.Ke_fijo = [];
cm.R_fija = false;
if cm.reductora
    [pm_, org_] = parametros_motor(cm.motor);
    if isempty(pm_)
        warning(['%s no tiene caracterizacion del motor solo: se parte de los valores de ROLL ' ...
                 'y Ke y R quedan libres.'], cm.motor);
        [pm_, org_] = parametros_motor('ROLL');
    else
        cm.Ke_fijo = pm_.Ka; cm.R_fija = true;
    end
    cm.p0 = struct('R_motor', pm_.R_motor, 'R', pm_.R, 'L', pm_.L, 'Ka', pm_.Ka, ...
                   'J', pm_.J, 'B', pm_.B, 'Tc', pm_.Tc);
    cm.motor_solo = cm.p0; cm.motor_solo_origen = org_;
    fprintf('Motor solo: parametros de %s\n', org_);
end
cm.p = cm.p0;                                      % parametros en uso, se van actualizando
setappdata(0, 'caracterizacion', cm);
setappdata(0, 'motor_actual', cm.nombre);
cm.carpeta = carpeta_capturas();
setappdata(0, 'caracterizacion', cm);
fprintf('\n=== Caracterizacion de %s (carpeta %s) ===\n', cm.nombre, cm.carpeta);
if cm.reductora
    fprintf('Reductora 1:%g, velocidad por %s (relacion %g), regimen desde %.0f ms.\n', cm.N, ...
            cm.velocidad, cm.relacion_as5600, cm.t_regimen*1e3);
end

try
    %% 3. Captura del barrido
    if cm.pasos.capturar
        fprintf(['\nPaso 1: barrido %s %%, %d escalones por duty. Eje libre, fuente de 24 V ' ...
                 'encendida, USB conectado.\n'], mat2str(cm.barrido.duties), cm.barrido.reps);
        input('Enter para empezar (Ctrl+C para cancelar): ', 's');
        setappdata(0, 'barrido_cfg_externa', cm.barrido);
        Capturar_Barrido
        cm = getappdata(0, 'caracterizacion');
    end

    %% 4. Regimen: Ke, Tc y B (con reductora, Ke fijo si el motor ya se midio)
    if cm.pasos.analizar
        fprintf('\nPaso 2: analisis en regimen (Ke, Tc, B)\n');
        archivo_barrido = '';                      % el mas reciente de la carpeta
        setappdata(0, 'analisis_cfg', struct('Ke_fijo', cm.Ke_fijo, 't_regimen', cm.t_regimen, ...
            'velocidad', lower(cm.velocidad)));
        Analizar_Barrido
        cm = getappdata(0, 'caracterizacion');
        if ~all(arrayfun(@(r) r.npuntos > 0, barrido.res))
            error('Hay duty sin datos de velocidad: revisar el sensor (%s).', cm.velocidad);
        end
        cm.regimen = barrido;
        cm.p.Ka = round(barrido.Ke, 5);
        cm.p.Tc = round(barrido.Tc, 6);
        cm.p.B  = round(barrido.B, 8);
        if cm.p.B <= 0 || cm.p.Tc <= 0
            error('Tc o B salieron negativos (Tc %.2e, B %.2e): revisar las capturas.', cm.p.Tc, cm.p.B);
        end
        if cm.reductora
            % J inicial para fmincon: la de la constante de tiempo de la velocidad (la del
            % motor solo puede estar lejos y el ajuste solo busca +/-30 % por ronda)
            Jm_ = barrido.J(isfinite(barrido.J) & barrido.J > 0);
            if ~isempty(Jm_), cm.p.J = median(Jm_); end
        end
        setappdata(0, 'caracterizacion', cm);
    end

    %% 5. Dinamica: J (y R_motor si no se conoce) con Ke, Tc y B fijos
    if cm.pasos.ajustar
        % R y J se compensan entre si (el error casi no cambia a lo largo de un valle) y
        % fmincon puede detenerse antes del minimo. Por eso el ajuste se repite partiendo
        % del resultado anterior hasta que ningun valor cambie mas de 1 % (maximo 4 rondas).
        % Esto tambien corre los limites de +/-30 % si un valor quedo contra uno de ellos.
        t_graf_ = 0.2;
        if cm.reductora, t_graf_ = min(t_post_, max(0.2, 5*cm.p.J*cm.p.R_motor/cm.p.Ka^2)); end
        setappdata(0, 'ajuste_cfg', struct('archivo_barrido', 'ultimo', 'ajustar_R', ~cm.R_fija, ...
            'ajustar_J', true, 'ajustar_L', false, 'ajustar_B', false, 'ajustar_Ke', false, ...
            'ajustar_Tc', false, 'solo_comparar', false, 'usar_as5600', cm.usar_as5600, ...
            'usar_tacometro', cm.usar_tacometro, 't_graf', t_graf_));
        for ronda_ = 1:4
            cm = getappdata(0, 'caracterizacion');
            fprintf('\nPaso 3, ronda %d: ajuste con fmincon (unos minutos)\n', ronda_);
            Ajuste_Modelo_Captura
            cm = getappdata(0, 'caracterizacion');
            cambio_ = max(abs(ajuste.p./ajuste.p0 - 1));
            for k_ = 1:numel(ajuste.nombres)
                switch ajuste.nombres{k_}
                    case 'R', cm.p.R_motor = ajuste.p(k_);
                    case 'J', cm.p.J = ajuste.p(k_);
                end
            end
            cm.ajuste = ajuste; cm.rondas_ajuste = ronda_;
            setappdata(0, 'caracterizacion', cm);
            if cambio_ < 0.01, break; end
        end
        if cambio_ >= 0.01
            warning('El ajuste no se estabilizo en 4 rondas (ultimo cambio %.1f %%).', 100*cambio_);
        end
        cm.p.R_motor = round(cm.p.R_motor, 3); cm.p.J = round(cm.p.J, 9);
        setappdata(0, 'caracterizacion', cm);
    end

    %% 6. Figuras medicion contra modelo con los parametros finales
    if cm.pasos.figuras
        fprintf('\nPaso 4: medicion contra modelo con los parametros finales\n');
        cfgf_ = struct('archivo_barrido', 'ultimo', 'solo_comparar', true, ...
            'usar_as5600', cm.usar_as5600, 'usar_tacometro', cm.usar_tacometro);
        if exist('t_graf_', 'var'), cfgf_.t_graf = t_graf_; end
        setappdata(0, 'ajuste_cfg', cfgf_);
        Ajuste_Modelo_Captura
        cm = getappdata(0, 'caracterizacion');
        cm.comparacion = comparacion;
    end
catch err_
    limpiar_caracterizacion();
    rethrow(err_);
end
limpiar_caracterizacion();

%% 7. Resultados
p = cm.p; p_inicial = cm.p0; motor = cm.nombre; fecha = char(datetime('now'));
info = struct('regimen', [], 'ajuste', [], 'comparacion', []);
if isfield(cm, 'regimen'), info.regimen = cm.regimen; end
if isfield(cm, 'ajuste'),  info.ajuste  = cm.ajuste;  end
if isfield(cm, 'comparacion'), info.comparacion = cm.comparacion; end
info.velocidad = cm.velocidad; info.relacion_as5600 = cm.relacion_as5600;
if cm.reductora
    % Lo que agrega la reductora (+ lo que este montado en la salida), en ambos ejes
    p.N = cm.N; p.J_motor = cm.motor_solo.J; p.Tc_motor = cm.motor_solo.Tc; p.B_motor = cm.motor_solo.B;
    p.J_agregada_salida = (p.J - p.J_motor)*p.N^2;   % kg.m2 en el eje de salida
    p.Tc_salida = p.Tc*p.N;                          % N.m en la salida, ideal (rendimiento 1)
end
archivo_p = fullfile(cm.carpeta, ['parametros_' motor '.mat']);
if isfile(archivo_p)
    % no se pisa: el anterior queda con su fecha
    copyfile(archivo_p, strrep(archivo_p, '.mat', ['_hasta_' char(datetime('now','Format','yyyyMMdd_HHmmss')) '.mat']));
end
save(archivo_p, 'p', 'p_inicial', 'motor', 'fecha', 'info');

nom = {'R_motor', 'L', 'Ka', 'J', 'B', 'Tc', 'R'};
uni = {'ohm', 'H', 'V.s/rad', 'kg.m2', 'N.m.s/rad', 'N.m', 'ohm'};
if cm.reductora
    org = {ternario(cm.R_fija, 'motor solo', 'ajuste fmincon'), 'motor solo', ...
           ternario(isempty(cm.Ke_fijo), 'regimen', 'motor solo'), 'ajuste fmincon (conjunto)', ...
           'regimen (conjunto)', 'regimen (conjunto)', 'motor solo'};
    titulo_ = 'motor solo y con reductora';
else
    org = {'ajuste fmincon', 'fija (LCR)', 'regimen', 'ajuste fmincon', 'regimen', 'regimen', ...
           'sin cambio (circuito con driver)'};
    titulo_ = 'parametros iniciales y finales';
end
fprintf('\n=== %s: %s ===\n', motor, titulo_);
fprintf('%-8s %12s %12s %8s   %s\n', 'Param.', 'Inicial', 'Final', 'Cambio', 'Origen');
for k_ = 1:numel(nom)
    a_ = p_inicial.(nom{k_}); b_ = p.(nom{k_});
    fprintf('%-8s %12.4g %12.4g %+7.1f%%   %s [%s]\n', nom{k_}, a_, b_, 100*(b_/a_ - 1), org{k_}, uni{k_});
end
tau_e = p.L/p.R_motor; tau_m = p.J*p.R_motor/(p.Ka^2 + p.R_motor*p.B);
fprintf('tau_e = %.2f ms, tau_mec = %.1f ms, Tc equivale a %.3f A\n', tau_e*1e3, tau_m*1e3, p.Tc/p.Ka);
if cm.reductora
    fprintf(['Con reductora 1:%g: J del conjunto %.2f veces la del motor; inercia agregada vista en ' ...
             'la salida %.2e kg.m2 (J_eje de Parametros_Control).\n'], p.N, p.J/p.J_motor, p.J_agregada_salida);
    fprintf(['Rozamiento seco del conjunto: %.3f A (motor solo %.3f A); en la salida %.3f N.m ' ...
             '(ideal, sin rendimiento).\n'], p.Tc/p.Ka, p.Tc_motor/p.Ka, p.Tc_salida);
    fprintf(['Ojo: Tc sale del regimen en movimiento. La corriente de despegue (eje quieto) se mide ' ...
             'aparte subiendo el comando despacio: suele ser mayor.\n']);
end
if isfield(cm, 'ajuste')
    fprintf('Error RMS normalizado del ajuste: %.4f\n', cm.ajuste.error_final);
end
fprintf('\nGuardado en %s\n', archivo_p);
fprintf('Para simularlo: motor = ''%s'' en Parametros_Motor_FFB.m.\n', motor);
fprintf('Figuras: %s (ke_rozamiento_*, aceleracion_*, *_modelo.png)\n', cm.carpeta);

function limpiar_caracterizacion()
% Quita el estado compartido para que los otros scripts vuelvan a su comportamiento normal
for n = {'caracterizacion', 'ajuste_cfg', 'barrido_cfg_externa', 'motor_actual', 'analisis_cfg'}
    if isappdata(0, n{1}), rmappdata(0, n{1}); end
end
end

function r = ternario(c, a, b)
if c, r = a; else, r = b; end
end
