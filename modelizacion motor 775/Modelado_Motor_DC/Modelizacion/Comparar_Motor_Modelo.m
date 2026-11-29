%% Compara cada motor real con SU PROPIO modelo y, si se pide, lo pule
% Para cada caso (ROLL, PITCH, ROLL_REDUCTORA, PITCH_REDUCTORA) toma las capturas de su
% carpeta (carpeta_capturas.m) y las simula con los parametros de ese mismo caso
% (parametros_motor.m: ROLL de Parametros_Motor_FFB.m, los demas de su parametros_*.mat).
% Asi un motor nunca se compara con el modelo del otro, ni el conjunto con reductora con el
% del motor solo. Los casos sin capturas o sin parametros se saltean.
%
% Por cada captura informa: error RMS de la corriente, pico de corriente, corriente y
% velocidad de regimen, y t63 de la velocidad (medido, modelo y diferencia), y sugiere que
% parametro revisar cuando una diferencia supera "umbral":
%   velocidad de regimen -> Ka (motor solo) o la relacion N / la medicion de velocidad
%                            (con reductora, Ka es la del motor y queda fija);
%   corriente de regimen -> rozamiento (Tc y B);
%   t63 de la velocidad   -> inercia J;
%   pico de corriente     -> R (o la tension medida en el arranque).
% Es una guia: cada parametro influye en mas de una medida.
%
% Con pulir = true ajusta con fmincon los parametros de "libres" sobre esas capturas,
% muestra el error antes y despues, y pregunta si guardarlos. ROLL (motor solo) tiene sus
% valores escritos en Parametros_Motor_FFB.m: para ese caso solo se imprimen las lineas a
% copiar. En los demas se actualiza parametros_<CASO>.mat (el anterior queda con fecha).
% Correr desde la carpeta Modelado_Motor_DC/Modelizacion. No hace falta el Pro Micro.

%% Configuracion
cmm.casos   = {'ROLL', 'PITCH', 'ROLL_REDUCTORA', 'PITCH_REDUCTORA'};
cmm.capturas = 'ultimo';  % 'ultimo' = el barrido mas reciente de cada caso; 'todos' = todos sus barridos
cmm.umbral  = 5;          % % de diferencia a partir del cual se sugiere revisar un parametro
cmm.pulir   = false;      % true: ajustar los parametros de "libres" y ofrecer guardarlos
cmm.libres  = {'J'};      % entre 'R', 'J', 'L', 'B', 'Ka', 'Tc'
cmm.t_graf  = [];         % s de las figuras; [] = 0,2 s (motor solo) o 0,5 s (con reductora)

%% Comparacion
cmm.resumen = struct('caso', {}, 'n', {}, 'e_rms', {}, 'pico', {}, 'Ireg', {}, 'wreg', {}, 't63', {});
for cmm_k = 1:numel(cmm.casos)
    cmm.caso = upper(cmm.casos{cmm_k});
    if strcmp(cmm.caso, 'ROLL')
        cmm.carp = fullfile(carpeta_registros(), 'capturas');
    else
        cmm.carp = fullfile(carpeta_registros(), ['capturas_' lower(cmm.caso)]);
    end
    cmm.lb = [dir(fullfile(cmm.carp, 'barrido_*.mat')); dir(fullfile(cmm.carp, 'reg', 'barrido_*.mat'))];
    if isempty(cmm.lb)
        fprintf('\n--- %s: sin barridos en %s, se saltea.\n', cmm.caso, cmm.carp);
        continue
    end
    [cmm.pp, cmm.org] = parametros_motor(cmm.caso);
    if isempty(cmm.pp)
        fprintf('\n--- %s: hay capturas pero no parametros (correr Caracterizar_Motor.m), se saltea.\n', cmm.caso);
        continue
    end
    % Capturas: las del barrido mas reciente o las de todos los barridos del caso
    [~, cmm.o] = sort([cmm.lb.datenum]); cmm.lb = cmm.lb(cmm.o);
    if strcmp(cmm.capturas, 'ultimo'), cmm.lb = cmm.lb(end); end
    cmm.lista = {};
    for cmm_j = 1:numel(cmm.lb)
        cmm.S = load(fullfile(cmm.lb(cmm_j).folder, cmm.lb(cmm_j).name), 'archivos');
        cmm.lista = [cmm.lista, cmm.S.archivos(:)'];
    end
    cmm.lista = unique(cmm.lista, 'stable');
    % Velocidad: AS5600 si las capturas la tienen; si no, tacometro
    cmm.f1 = fullfile(cmm.carp, cmm.lista{1});
    if ~isfile(cmm.f1), cmm.f1 = fullfile(cmm.carp, 'reg', cmm.lista{1}); end
    cmm.S = load(cmm.f1, 'cap');
    cmm.as5600 = isfield(cmm.S.cap, 'w_as5600') && ~isempty(cmm.S.cap.w_as5600);
    cmm.tg = cmm.t_graf;
    if isempty(cmm.tg), cmm.tg = 0.2 + 0.3*contains(cmm.caso, 'REDUCTORA'); end
    fprintf('\n=== %s: %d capturas de %d barrido(s), modelo de %s, velocidad por %s ===\n', ...
            cmm.caso, numel(cmm.lista), numel(cmm.lb), cmm.org, ternario(cmm.as5600, 'AS5600', 'tacometro'));

    setappdata(0, 'motor_elegido', cmm.caso);
    setappdata(0, 'ajuste_cfg', struct('archivo_barrido', '', 'capturas', {cmm.lista}, ...
        'solo_comparar', true, 'usar_as5600', cmm.as5600, 'usar_tacometro', ~cmm.as5600, ...
        't_graf', cmm.tg));
    try
        Ajuste_Modelo_Captura
    catch cmm_err
        rmappdata(0, 'motor_elegido'); rmappdata(0, 'ajuste_cfg');
        rethrow(cmm_err);
    end
    cmm.e0 = e0;
    q_ = comparacion;
    d_ = @(a, b) 100*mean(abs([a]./[b] - 1), 'omitnan');
    r_ = struct('caso', cmm.caso, 'n', numel(q_), 'e_rms', mean([q_.e_rms_A]), ...
        'pico', d_([q_.pico_mod], [q_.pico_med]), 'Ireg', d_([q_.Ireg_mod], [q_.Ireg_med]), ...
        'wreg', d_([q_.wreg_mod], [q_.wreg_med]), 't63', d_([q_.t63_mod], [q_.t63_med]));
    cmm.resumen(end+1) = r_;
    % Sugerencias
    cmm.sug = {};
    if r_.wreg > cmm.umbral
        if contains(cmm.caso, 'REDUCTORA')
            cmm.sug{end+1} = sprintf(['velocidad de regimen %.1f %%: revisar la relacion N (relacion_as5600) ' ...
                'o la medicion de velocidad; Ka es la del motor solo'], r_.wreg);
        else
            cmm.sug{end+1} = sprintf('velocidad de regimen %.1f %%: revisar Ka', r_.wreg);
        end
    end
    if r_.Ireg > cmm.umbral, cmm.sug{end+1} = sprintf('corriente de regimen %.1f %%: revisar Tc y B', r_.Ireg); end
    if r_.t63  > cmm.umbral, cmm.sug{end+1} = sprintf('t63 de la velocidad %.1f %%: revisar J', r_.t63); end
    if r_.pico > cmm.umbral, cmm.sug{end+1} = sprintf('pico de corriente %.1f %%: revisar R', r_.pico); end
    if isempty(cmm.sug)
        fprintf('%s: todas las diferencias medias por debajo de %g %%.\n', cmm.caso, cmm.umbral);
    else
        fprintf('%s, sugerencias:\n', cmm.caso); fprintf('  - %s\n', cmm.sug{:});
    end

    %% Pulido (opcional)
    if cmm.pulir
        fprintf('\n%s: pulido de %s con fmincon\n', cmm.caso, strjoin(cmm.libres, ', '));
        setappdata(0, 'ajuste_cfg', struct('archivo_barrido', '', 'capturas', {cmm.lista}, ...
            'solo_comparar', false, 'usar_as5600', cmm.as5600, 'usar_tacometro', ~cmm.as5600, ...
            'ajustar_R', ismember('R', cmm.libres), 'ajustar_J', ismember('J', cmm.libres), ...
            'ajustar_L', ismember('L', cmm.libres), 'ajustar_B', ismember('B', cmm.libres), ...
            'ajustar_Ke', ismember('Ka', cmm.libres), 'ajustar_Tc', ismember('Tc', cmm.libres), ...
            't_graf', cmm.tg));
        try
            Ajuste_Modelo_Captura
        catch cmm_err
            rmappdata(0, 'motor_elegido'); rmappdata(0, 'ajuste_cfg');
            rethrow(cmm_err);
        end
        cmm.nuevo = cmm.pp;
        for cmm_j = 1:numel(ajuste.nombres)
            cmm.campo = ajuste.nombres{cmm_j};
            if strcmp(cmm.campo, 'R'), cmm.campo = 'R_motor'; end   % capturas con tension en bornes
            cmm.nuevo.(cmm.campo) = ajuste.p(cmm_j);
        end
        fprintf('%s: error RMS normalizado %.4f -> %.4f\n', cmm.caso, ajuste.error_inicial, ajuste.error_final);
        cmm.resp = input('Guardar los valores pulidos? (s/n): ', 's');
        if strcmpi(strtrim(cmm.resp), 's')
            if strcmp(cmm.caso, 'ROLL')
                fprintf('ROLL tiene sus valores en Parametros_Motor_FFB.m. Copiar alli:\n');
                for cmm_j = 1:numel(ajuste.nombres)
                    cmm.campo = ajuste.nombres{cmm_j}; if strcmp(cmm.campo, 'R'), cmm.campo = 'R_motor'; end
                    fprintf('  %s = %.4g;\n', cmm.campo, cmm.nuevo.(cmm.campo));
                end
                fprintf('y actualizar el comentario de origen, la tesis (cap. 12) y la planilla.\n');
            else
                cmm.S = load(cmm.org); cmm.anterior = cmm.S.p;
                copyfile(cmm.org, strrep(cmm.org, '.mat', ['_hasta_' char(datetime('now','Format','yyyyMMdd_HHmmss')) '.mat']));
                cmm.S.p = cmm.nuevo;
                if isfield(cmm.S.p, 'N') && isfield(cmm.S.p, 'J_motor')
                    cmm.S.p.J_agregada_salida = (cmm.S.p.J - cmm.S.p.J_motor)*cmm.S.p.N^2;
                    cmm.S.p.Tc_salida = cmm.S.p.Tc*cmm.S.p.N;
                end
                if ~isfield(cmm.S, 'info') || ~isstruct(cmm.S.info), cmm.S.info = struct(); end
                if ~isfield(cmm.S.info, 'pulidos'), cmm.S.info.pulidos = {}; end
                cmm.S.info.pulidos{end+1} = struct('fecha', char(datetime('now')), 'anterior', cmm.anterior, ...
                    'ajuste', ajuste, 'capturas', {cmm.lista});
                cmm.S.fecha = char(datetime('now'));
                cmm_Sg = cmm.S; save(cmm.org, '-struct', 'cmm_Sg'); clear cmm_Sg
                fprintf('Guardado en %s (el anterior quedo con la fecha en el nombre).\n', cmm.org);
            end
        end
    end
end
if isappdata(0, 'motor_elegido'), rmappdata(0, 'motor_elegido'); end
if isappdata(0, 'ajuste_cfg'), rmappdata(0, 'ajuste_cfg'); end

%% Resumen
fprintf('\n=== Resumen: diferencia media modelo/medido por caso (cada uno con su propio modelo) ===\n');
fprintf('%-16s %4s %9s %8s %8s %8s %8s\n', 'Caso', 'capt', 'e RMS [A]', 'pico', 'I reg', 'w reg', 't63');
for cmm_k = 1:numel(cmm.resumen)
    r_ = cmm.resumen(cmm_k);
    fprintf('%-16s %4d %9.3f %7.1f%% %7.1f%% %7.1f%% %7.1f%%\n', r_.caso, r_.n, r_.e_rms, r_.pico, ...
            r_.Ireg, r_.wreg, r_.t63);
end
fprintf('(NaN: la medida no existe en esas capturas. Figuras: <captura>_modelo.png en cada carpeta)\n');
resumen_comparacion = cmm.resumen;

function r = ternario(c, a, b)
if c, r = a; else, r = b; end
end
