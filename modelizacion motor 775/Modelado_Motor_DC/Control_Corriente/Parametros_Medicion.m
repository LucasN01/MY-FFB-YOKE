%% Parametros de Control_Corriente_Medicion.slx: un segmento medido en el banco
% Variables que se pueden fijar antes de correrlo:
%   archivo_vuelo  .mat de Capturar_Vuelo ([] o sin definir = el mas reciente de capturas_vuelo)
%   segmento       segmento de la captura (1 por defecto)
%   usar_banco     1 = lazo abierto con el mismo pulso que se mando al banco (para comparar con
%                  la corriente medida): el modelo le aplica la curva medida del BTS7960 y no
%                  compensa (el pulso enviado ya venia compensado o no); 0 = el PI con los
%                  mismos comandos, con la compensacion del controlador
% Sin capturas todavia: simula un perfil 'vuelo' por LPWM a 20 kHz, compensado, sin corriente
% medida (prediccion del ensayo).
% Despues se puede cambiar cualquier variable (R, L, t_perdido, usar_conmutado...) y simular.

if ~exist('segmento','var') || isempty(segmento), segmento = 1; end
if ~exist('usar_banco','var') || isempty(usar_banco), usar_banco = 1; end
dir_pm = fileparts(mfilename('fullpath'));
if ~exist('archivo_vuelo','var') || isempty(archivo_vuelo)
    l_pm = dir(fullfile(dir_pm,'..','..','registros','capturas_vuelo','vuelo_*.mat'));
    l_pm = l_pm(~endsWith({l_pm.name}, '_comparacion.mat'));
    if isempty(l_pm), archivo_vuelo = '';
    else, [~,o_pm] = max([l_pm.datenum]); archivo_vuelo = fullfile(l_pm(o_pm).folder, l_pm(o_pm).name); end
end

if isempty(archivo_vuelo)
    % Sin medicion: el mismo calculo de pulso que haria Capturar_Vuelo con 24 V
    if ~exist('eje','var'), eje = 'ROLL'; end
    clear fs_pwm; evalc('Parametros_Control');
    u_pm = [0; 0; Perfil_Vuelo('vuelo', 66, eje, segmento, cmd_max, -1); 0; 0];
    [o_pm, top_pm] = ocr_vuelo(u_pm, I_FS, R, Vbus, fs, true);
    d_pm = o_pm / top_pm;
    t_pm = []; i_pm = [];
    hay_medicion = false; modo_pi = false;
    fprintf('Sin capturas en registros/capturas_vuelo: perfil ''vuelo'' simulado (sin corriente medida).\n');
else
    S_pm = load(archivo_vuelo, 'cap'); cap = S_pm.cap;
    assert(segmento >= 1 && segmento <= numel(cap.seg), 'La captura tiene %d segmentos.', numel(cap.seg));
    eje = cap.eje;
    if isfield(cap,'fpwm'), fs_pwm = cap.fpwm; else, fs_pwm = 20e3; end   % capturas viejas: 20 kHz
    evalc('Parametros_Control'); clear fs_pwm
    I_FS = cap.I_FS;
    eje_trabado = strcmp(cap.condicion, 'trabado');
    sg_pm = cap.seg(segmento);
    Vbus = sg_pm.vbus_med; Vmax = Dmax*Vbus;      % tension medida durante el segmento
    u_pm = sg_pm.u; d_pm = sg_pm.duty; t_pm = sg_pm.t; i_pm = sg_pm.i;
    % Cero del ACS712: cada segmento empieza con 2 comandos en 0 y el motor quieto, asi que la
    % media del primer comando (2 ms) es el corrimiento del cero y se resta (corregir_cero = 0
    % lo anula). En vacio se vio un corrimiento de 0,7 A despues del primer segmento.
    if ~exist('corregir_cero','var') || isempty(corregir_cero), corregir_cero = 1; end
    npc_pm = round(Ts_cmd / cap.dt);
    cero_pm = zeros(1, numel(cap.seg));
    if corregir_cero
        for q_pm = 1:numel(cap.seg), cero_pm(q_pm) = mean(cap.seg(q_pm).i(1:npc_pm)); end
    end
    i_pm = i_pm - cero_pm(segmento);
    % Signo del ACS712: depende de por donde pasa el cable. Si la corriente medida va al reves
    % que el comando (correlacion negativa en toda la captura), se invierte.
    c_pm = 0;
    for q_pm = 1:numel(cap.seg)
        g_pm = cap.seg(q_pm); n_pm = min(floor(numel(g_pm.i)/npc_pm), numel(g_pm.u));
        c_pm = c_pm + sum((g_pm.i(1:n_pm*npc_pm) - cero_pm(q_pm)) .* repelem(g_pm.u(1:n_pm), npc_pm));
    end
    signo_i = 1; if c_pm < 0, signo_i = -1; end
    if signo_i < 0
        fprintf('AVISO: el ACS712 mide con el signo opuesto al del comando: se invierte la corriente medida.\n');
    end
    if abs(cero_pm(segmento)) > 0.1
        fprintf('AVISO: segmento %d: el cero del ACS712 estaba corrido %.2f A; se resto.\n', segmento, cero_pm(segmento));
    end
    i_pm = signo_i * i_pm;
    hay_medicion = true;
    % Captura con el PI en el banco: el modelo se compara con el PI (usar_banco = 0), con las
    % ganancias, el techo de tension y el sensor del banco (ACS712 directo al ADC de 10 bits del
    % Pro Micro, sin divisor; ruido medido 0,026 A rms)
    modo_pi = isfield(cap,'modo') && strcmp(cap.modo,'pi');
    if modo_pi
        usar_banco = 0; Kp = cap.Kp; Ki = cap.Ki; Vmax = cap.vmax_V;
        if ~(isfield(cap,'placa') && strcmp(cap.placa,'pico2'))
            % Pro Micro: ACS712 directo al ADC de 10 bits (la Pico 2 usa el sensor del modelo:
            % divisor 4,7k/6,8k con 2,2 nF y ADC de 12 bits)
            k_div = 1; tau_div = 1e-6; t_adc = tau_div; lsb_adc = 5/1023; ruido_A = 0.026;   % tau_div chico pero no nulo (con 1 ns el integrador se vuelve rigido)
        else
            % Pico 2: medicion promediada si la captura lo dice, y ruido medido en la propia
            % captura (segunda mitad de cada comando en 0 precedido por otro en 0)
            prom_adc = double(isfield(cap,'promedio') && cap.promedio == 1);
            z_pm = [];
            for q_pm = 1:numel(cap.seg)
                g_pm = cap.seg(q_pm); uu_pm = g_pm.u(:); n_pm = min(numel(uu_pm), floor(numel(g_pm.i)/npc_pm));
                for j_pm = 2:n_pm
                    if uu_pm(j_pm) == 0 && uu_pm(j_pm-1) == 0
                        w_pm = g_pm.i((j_pm-1)*npc_pm + (floor(npc_pm/2)+1:npc_pm)); z_pm = [z_pm; w_pm(:) - mean(w_pm)]; %#ok<AGROW>
                    end
                end
            end
            if numel(z_pm) > 50
                m_pm = floor(npc_pm/2); r_pm = std(z_pm) * sqrt(m_pm/(m_pm-1));
                ruido_A = r_pm * sqrt(1 + prom_adc*(n_prom-1));   % ruido_A es el de una muestra
                if prom_adc, tx_pm = 'media del periodo'; else, tx_pm = 'una muestra'; end
                fprintf('Ruido de la medicion en la captura: %.3f A rms (%s)\n', r_pm, tx_pm);
            end
        end
    end
    fprintf('%s, segmento %d: %s, %s, Vbus %.2f V, I_FS %.1f A, PWM %.0f Hz\n', archivo_vuelo, segmento, ...
        eje, cap.condicion, Vbus, I_FS, fs);
end
if usar_banco, usar_comp = 0; end                 % el pulso del banco ya es el que se pidio
t_cmd_pm = (0:numel(u_pm)-1)' * Ts_cmd;
cmd_ws  = [t_cmd_pm, u_pm];                       % comando +-1 (define I* = u*I_FS)
duty_ws = [t_cmd_pm, d_pm];                       % pulso pedido al BTS7960 (con signo)
if hay_medicion, imed_ws = [t_pm, i_pm]; else, imed_ws = [0 0; t_cmd_pm(end)+Ts_cmd 0]; end   % sin medicion: 0 (NaN no se admite)
t_fin_control = numel(u_pm) * Ts_cmd;
clear tx_pm z_pm uu_pm j_pm w_pm m_pm r_pm dir_pm l_pm o_pm top_pm S_pm sg_pm u_pm d_pm t_pm i_pm t_cmd_pm npc_pm c_pm q_pm g_pm n_pm cero_pm
