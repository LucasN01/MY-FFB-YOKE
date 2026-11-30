%% Ensayo en banco: comandos de vuelo cada 2 ms y corriente medida con el ACS712
% Motor 775 SIN reductora, con el sketch captura_vuelo.ino (Pro Micro + BTS7960 + ACS712).
% Antes: cargar el sketch, cerrar el monitor serie del IDE (MATLAB no abre el puerto si el
% IDE lo tiene abierto), USB conectado y despues encender la fuente de 24 V.
%
% Lazo ABIERTO: cada comando u (-1..1) pide el ciclo de trabajo EFECTIVO
%     D = u * I_FS * R / Vbus
% que con el rotor trabado deja I* = u * I_FS en regimen (lo que el PI daria en regimen, sin
% su parte rapida). Con cv.compensar = true (por defecto) se manda el pulso que, segun la curva
% medida del BTS7960 (driver_bts7960.m), entrega ese ciclo efectivo: sin compensar, a 20 kHz
% los pulsos de menos de ~6 us no llegan al motor. Con compensacion se usa la R del motor
% (0,66 ohm); sin compensacion, la del circuito (0,869 ohm, que incluye la perdida del driver).
%
% Conexion (banco del 29/11/2026): A1 (divisor 27k/5,6k y 0,1 uF) esta en el borne del motor
% que maneja LPWM (pin 10). Por eso el sentido por defecto es -1 (comandos por LPWM): trabar el
% eje en el sentido en que gira con LPWM. A1 da la tension media real en bornes de cada
% comando de ese sentido. La tension de la fuente se escribe en cv.vbus (multimetro en B+).
%
% Cada segmento son hasta 70 comandos (2 en cero, el perfil y 2 en cero); a 20 kHz, 70
% comandos (140 ms) con una muestra de corriente cada 0,1 ms (f/1000 muestras por comando).
% Entre segmentos el motor se apaga cv.pausa segundos.
% Resultado: registros/capturas_vuelo/vuelo_<EJE>_<condicion>_<fecha>.mat (estructura cap).
% Despues: Comparar_Vuelo (medido contra Control_Corriente_Medicion.slx).
%
% cv.modo = 'pi': el LAZO DE CORRIENTE corre en el Pro Micro (comando w del sketch) con las
% ganancias de Parametros_Control: cada comando es la corriente pedida y el PI, a 20 kHz con
% la compensacion del driver, ajusta el pulso con la corriente medida por el ACS712. La salida
% se limita a cv.vmax_pi (OCR efectivo; 101 = 6 V, ~6,6 A con el eje trabado) por seguridad.
% El signo del ACS712 se detecta con un pulso corto en lazo abierto (cv.signo_acs = [] ) o
% se fija con +1/-1: si estuviera mal, la realimentacion seria positiva y saltaria el corte.
%
% Pico 2 (1/12/2026): la corriente es la media de cada periodo de PWM (6 muestras del ADC
% continuo, cv.promedio = 1) o una sola muestra (cv.promedio = 0, como antes); cv.smps = 1
% pone el regulador de la Pico en PWM (menos ruido en el ADC). Cada segmento informa cuanto se
% corrio el cero seguido con el driver apagado (seg.cero_deriva_A).

if exist('limpiar_','var'), clear limpiar_; end   % cierra el puerto si la corrida anterior fallo
if ~exist('cv','var') || ~isstruct(cv), cv = struct(); end
def_ = struct( ...
    'puerto',     'COM9', ...      % ver en el IDE (Herramientas > Puerto) o con serialportlist
    'eje',        'ROLL', ...      % motor usado (para R e I_FS del calculo del ciclo)
    'condicion',  'trabado', ...   % 'trabado' (eje bloqueado, sin reductora) o 'vacio' (eje libre)
    'perfil',     'vuelo', ...     % 'vuelo', 'exigente', 'escalones' (Perfil_Vuelo.m) o una lista de
                               ...     % corrientes en A, una cada 2 ms: [1 0.5 2 1.5 0 3 ...] (se repite
                               ...     % en cada segmento; si es mas larga que un segmento, se reparte)
    'sentido',    [], ...          % [] = el sentido trabado: -1 en el Pro Micro (LPWM, pin 10) y +1 en la Pico 2 (GP6 = LPWM);
                               ...     % 0 = los dos (solo si el eje esta trabado de los dos lados)
    'fpwm',       20000, ...       % Hz del PWM (5000 a 25000, multiplo de 1000)
    'compensar',  true, ...        % pedir el pulso que compensa la curva medida del driver
    'vbus',       [], ...          % V de la fuente medida con multimetro (obligatoria con cv.a1 = 'bornes')
    'a1',         'bornes', ...    % que mide A1: 'bornes' (un borne del motor) o 'fuente' (B+)
    'a1_lado',    [], ...          % signo de los comandos que manejan el borne de A1 ([] = igual que el sentido por defecto)
    'tau_a1',     [], ...          % s: filtro de A1 ([] = 27k||5,6k con 0,1 uF en el Pro Micro; 27k||3,9k con 0,1 uF en la Pico 2)
    'segmentos',  5, ...           % capturas de hasta 70 comandos
    'pausa',      2, ...           % s entre segmentos (enfria y frena el rotor)
    'I_FS',       [], ...          % A del comando 1 ([] = el de Parametros_Control: 5 ROLL, 4 PITCH)
    'R_mapeo',    [], ...          % ohm para calcular el ciclo ([] = segun cv.compensar)
    'corte',      [], ...          % A de corte del sketch ([] = automatico segun la condicion)
    'calibrar_cero', true, ...     % z antes de empezar (motor quieto)
    'semilla',    1, ...
    'modo',       'abierto', ...   % 'abierto' (pulso fijo por comando) o 'pi' (lazo de corriente en el banco)
    'signo_acs',  [], ...          % modo pi: +1/-1, o [] para detectarlo con un pulso corto
    'vmax_pi',    101, ...         % modo pi: limite de la salida del PI en OCR efectivo (101 = 6 V a 24 V)
    'placa',      'promicro', ...  % 'promicro' (captura_vuelo.ino) o 'pico2' (captura_vuelo_pico2.ino)
    'promedio',   1, ...           % Pico 2: 1 = media del periodo de PWM, 0 = una muestra
    'smps',       1);              % Pico 2: 1 = regulador en PWM (menos ruido), 0 = PFM
for f_ = fieldnames(def_)', if ~isfield(cv, f_{1}), cv.(f_{1}) = def_.(f_{1}); end, end
clear def_ f_
assert(any(strcmpi(cv.condicion, {'trabado','vacio'})), 'cv.condicion: ''trabado'' o ''vacio''.');
assert(cv.fpwm >= 5000 && cv.fpwm <= 25000 && mod(cv.fpwm,1000) == 0, 'cv.fpwm: 5000 a 25000, multiplo de 1000.');
es_pi_ = strcmpi(cv.modo, 'pi');
es_pico_ = strcmpi(cv.placa, 'pico2');
% Sentido por defecto: el borne trabado y con A1 es el que maneja LPWM del IBT-2; en el Pro Micro
% eso es un comando negativo y en la Pico 2 (polaridad invertida a pedido del usuario) positivo.
if isempty(cv.sentido), if es_pico_, cv.sentido = 1; else, cv.sentido = -1; end, end
if isempty(cv.a1_lado), if es_pico_, cv.a1_lado = 1; else, cv.a1_lado = -1; end, end
if isempty(cv.tau_a1)
    if es_pico_, cv.tau_a1 = (27e3*3.9e3/(27e3+3.9e3))*0.1e-6; else, cv.tau_a1 = 4.6e3*0.1e-6; end
end
assert(~es_pi_ || cv.fpwm == 20000, 'El modo pi es solo a 20 kHz.');

% Modelo (R, I_FS, cmd_max) del eje elegido
dir_cv = fileparts(mfilename('fullpath'));
eje = upper(cv.eje); fs_pwm = cv.fpwm; evalc('Parametros_Control'); clear fs_pwm
if isempty(cv.I_FS), cv.I_FS = I_FS; end
if isempty(cv.R_mapeo)
    if cv.compensar, cv.R_mapeo = R; else, cv.R_mapeo = R_disenio; end
end
TOP_ = round(8e6/cv.fpwm); OCR_MAX_ = floor(0.30*TOP_); POR_CMD_ = cv.fpwm/1000;
N_CMD_ = min(70, floor(1400/POR_CMD_));
Imax_ = cv.I_FS * cmd_max;
if isempty(cv.corte)
    if strcmpi(cv.condicion,'trabado'), cv.corte = min(6, 1.25*Imax_ + 0.3);
    else, cv.corte = min(15, 2.2*Imax_ + 0.5); end   % en vacio una inversion puede duplicar la corriente
end

sp_ = serialport(cv.puerto, 115200, 'Timeout', 10);
configureTerminator(sp_, 'LF');
limpiar_ = onCleanup(@() delete(sp_));
pause(2); flush(sp_);                         % el Pro Micro se reinicia al abrir el puerto
writeline(sp_, sprintf('f %d', cv.fpwm)); l_ = strtrim(readline(sp_)); disp(l_);
if ~startsWith(l_, '# f_pwm='), error('El sketch no acepto la frecuencia (cargar la version nueva de captura_vuelo.ino): %s', l_); end
if es_pico_
    writeline(sp_, sprintf('a %d', cv.promedio)); l_ = strtrim(readline(sp_)); disp(l_);
    if ~startsWith(l_, '# medicion'), error('El sketch no acepto el modo de medicion (cargar la version nueva de captura_vuelo_pico2.ino): %s', l_); end
    writeline(sp_, sprintf('s %d', cv.smps)); l_ = strtrim(readline(sp_)); disp(l_);
end
if cv.calibrar_cero
    writeline(sp_, 'z'); l_ = strtrim(readline(sp_)); disp(l_);
    if contains(l_, 'ERROR'), error('Cero del ACS712: %s', l_); end
end
writeline(sp_, '?'); readline(sp_); l_ = strtrim(readline(sp_)); disp(l_);
kV_ = sscanf(extractAfter(l_, 'kV='), '%f', 1);
if strcmpi(cv.a1, 'fuente')
    Vbus0_ = sscanf(extractAfter(l_, 'A1='), '%f', 1);
    if ~isempty(cv.vbus), Vbus0_ = cv.vbus; end
else
    if isempty(cv.vbus), error(['A1 esta en un borne del motor: medir la fuente con el multimetro ' ...
        'y poner cv.vbus = <V>; antes de correr.']); end
    Vbus0_ = cv.vbus;
end
if isempty(Vbus0_) || Vbus0_ < 8, error('Vbus = %g V: encender la fuente de 24 V.', Vbus0_); end
[o_max_, ~] = ocr_vuelo(cmd_max, cv.I_FS, cv.R_mapeo, Vbus0_, cv.fpwm, cv.compensar);
fprintf(['Vbus = %.2f V, PWM %d Hz%s; comando 1 -> D efectivo %.1f %% (%.2f A con R = %.3f ohm); ' ...
    'comando maximo -> OCR %d de %d; corte %.1f A\n'], Vbus0_, cv.fpwm, ternario_(cv.compensar, ', compensado', ''), ...
    100*cv.I_FS*cv.R_mapeo/Vbus0_, cv.I_FS, cv.R_mapeo, o_max_, TOP_, cv.corte);
if o_max_ > OCR_MAX_, error('El ciclo pedido supera el 30 %% del sketch.'); end
apc1_ = 5/1023/0.1;                           % A por cuenta del ADC (ACS712 de 20 A, escala 1)
if es_pi_
    % Ganancias enteras del sketch (salida en OCR efectivo * 4096, error en cuentas del ADC)
    kocr_ = TOP_ / Vbus0_;
    kpQ_ = round(Kp * apc1_ * kocr_ * 4096); kiQ_ = round(Ki * Ts * apc1_ * kocr_ * 4096);
    awQ_ = round(4096 * Ts / tau_e);
    if es_pico_
        % Pico 2: PI en punto flotante, ganancias en unidades fisicas
        writeline(sp_, sprintf('G %.6f %.3f %.6e %.3f %.3f', Kp, Ki, tau_e, Vbus0_, cv.vmax_pi/kocr_));
    else
        writeline(sp_, sprintf('g %d %d %d %d', kpQ_, kiQ_, awQ_, cv.vmax_pi));
    end
    l_ = strtrim(readline(sp_)); disp(l_);
    if ~startsWith(l_, '# ganancias'), error('El sketch no acepto las ganancias (cargar la version nueva): %s', l_); end
    fprintf('PI en el banco: Kp %.3f V/A, Ki %.0f V/(A s); salida limitada a %.2f V\n', Kp, Ki, cv.vmax_pi/kocr_);
    if isempty(cv.signo_acs)
        % pulso de ~1 A en lazo abierto para ver con que signo mide el ACS712
        if cv.sentido == 0, sp1_ = cv.a1_lado; else, sp1_ = sign(cv.sentido); end
        o1_ = ocr_vuelo(sp1_ / cv.I_FS, cv.I_FS, cv.R_mapeo, Vbus0_, cv.fpwm, cv.compensar);
        pr_ = [0 0 o1_ o1_ o1_ o1_ 0 0];
        writeline(sp_, sprintf('p %d', numel(pr_))); writeline(sp_, strjoin(compose('%d', pr_), ' '));
        readline(sp_); writeline(sp_, 'v 6');
        [cab1_, q1_] = leer_vuelo_(sp_);
        im_ = mean(q1_(61:120)) * sscanf(extractAfter(cab1_, 'a_por_cuenta='), '%f', 1);
        if abs(im_) < 0.2, error('Pulso de prueba: %.2f A. No se detecto corriente (revisar fuente y trabado).', im_); end
        cv.signo_acs = sign(im_) * sign(o1_);
        fprintf('Signo del ACS712: %+d (pulso de prueba: %.2f A)\n', cv.signo_acs, im_);
        pause(0.5);
    end
end
if isnumeric(cv.perfil)
    % Lista de corrientes en A (una cada 2 ms): se reparte en segmentos
    lista_ = cv.perfil(:);
    assert(all(lista_ >= 0), 'cv.perfil: poner las corrientes positivas; el sentido lo da cv.sentido.');
    assert(all(lista_ <= Imax_ + 1e-9), 'cv.perfil: el maximo es I_FS*cmd_max = %.2f A.', Imax_);
    if cv.sentido == 0, cv.sentido = cv.a1_lado; end
    if numel(lista_) > N_CMD_-4, cv.segmentos = ceil(numel(lista_) / (N_CMD_-4)); end
end

cap = struct('fecha', datestr(now,'yyyymmdd_HHMMSS'), 'eje', eje, 'condicion', lower(cv.condicion), ...
    'perfil', cv.perfil, 'sentido', cv.sentido, 'fpwm', cv.fpwm, 'compensar', cv.compensar, ...
    'I_FS', cv.I_FS, 'R_mapeo', cv.R_mapeo, 'Vbus_previa', Vbus0_, ...
    'top', TOP_, 'dt', 2/cv.fpwm, 'Ts_cmd', 2e-3, 'corte', cv.corte, 'a1', lower(cv.a1), ...
    'a1_lado', cv.a1_lado, 'kV', kV_, 'tau_a1', cv.tau_a1, 'modo', lower(cv.modo), 'placa', lower(cv.placa), 'seg', struct([]));
if es_pico_, cap.promedio = cv.promedio; cap.smps = cv.smps; end
if es_pi_
    cap.Kp = Kp; cap.Ki = Ki; cap.signo_acs = cv.signo_acs; cap.vmax_V = cv.vmax_pi / kocr_;
    cap.ganancias = [kpQ_ kiQ_ awQ_ cv.vmax_pi];
end
for s_ = 1:cv.segmentos
    if isnumeric(cv.perfil)
        if numel(lista_) > N_CMD_-4
            l2_ = lista_((s_-1)*(N_CMD_-4)+1 : min(s_*(N_CMD_-4), numel(lista_)));
        else
            l2_ = lista_;
        end
        u_ = sign(cv.sentido) * l2_ / cv.I_FS; u_ = [u_; zeros(N_CMD_-4-numel(u_), 1)]; %#ok<AGROW>
        origen_ = sprintf('lista de %d corrientes en A', numel(l2_));
    else
        [u_, origen_] = Perfil_Vuelo(cv.perfil, N_CMD_-4, eje, cv.semilla + s_ - 1, cmd_max, cv.sentido);
    end
    u_ = [0; 0; u_; 0; 0];
    [ocr_, ~, Dobj_] = ocr_vuelo(u_, cv.I_FS, cv.R_mapeo, Vbus0_, cv.fpwm, cv.compensar);
    if cv.calibrar_cero && s_ > 1
        % cero del ACS712 antes de cada segmento (con el driver apagado no circula corriente
        % aunque el motor siga girando): en vacio se corrio 0,7 A despues del primero
        writeline(sp_, 'z'); readline(sp_);
    end
    if es_pi_ && es_pico_, env_ = round(u_ * cv.I_FS * 1000);   % Pico 2: corriente en mA
    elseif es_pi_, env_ = round(u_ * cv.I_FS / apc1_);          % Pro Micro: corriente en cuentas del ADC
    else, env_ = ocr_; end
    writeline(sp_, sprintf('p %d', numel(env_)));
    writeline(sp_, strjoin(compose('%d', env_), ' '));
    l_ = strtrim(readline(sp_));
    if ~startsWith(l_, '# perfil n='), error('El sketch no acepto el perfil: %s', l_); end
    if es_pi_, writeline(sp_, sprintf('w %.2f %d', cv.corte, cv.signo_acs));
    else, writeline(sp_, sprintf('v %.2f', cv.corte)); end
    [cab_, q_, a1_] = leer_vuelo_(sp_);
    v_ = @(nom) sscanf(extractAfter(cab_, [nom '=']), '%f', 1);
    if es_pi_
        % los dos numeros de cada comando son la suma (2*POR_CMD periodos) y el ultimo OCR pedido
        ocr_ = round(a1_(:,1) / (2*POR_CMD_)); a1_(:) = 0;
    end
    % A1 por comando: media sin el filtro RC, v = media(vf) + tau*(vf_fin - vf_ini)/2 ms
    vf_med_ = a1_(:,1)/POR_CMD_*kV_; vf_fin_ = a1_(:,2)*kV_; vf_ini_ = [0; vf_fin_(1:end-1)];
    va1_ = vf_med_ + cv.tau_a1*(vf_fin_ - vf_ini_)/2e-3;
    apc_ = v_('a_por_cuenta');
    i_ = q_(:) * apc_ + (v_('cero_int') - v_('cero')) * apc_ / v_('escala');
    dt_ = v_('dt_s');
    % Tension en bornes con signo: solo en los comandos que manejan el borne de A1
    if strcmpi(cv.a1,'fuente'), vb_ = v_('a1_med'); v_bornes_ = nan(size(va1_));
    else
        vb_ = Vbus0_; v_bornes_ = cv.a1_lado * va1_;
        v_bornes_(sign(ocr_(1:numel(va1_))) ~= cv.a1_lado) = NaN;
    end
    sg_ = struct('u', u_, 'ocr', ocr_, 'duty', ocr_ / TOP_, 'duty_obj', Dobj_, 'origen', origen_, ...
        't', (0:numel(i_)-1)' * dt_, 'i', i_, 'vbus_med', vb_, 'v_bornes', v_bornes_, 'a1_V', va1_, ...
        'escala', v_('escala'), 'disparo', v_('disparo'), 'saturadas', v_('saturadas'), 'completa', v_('completa'));
    if es_pico_
        nn0_ = @(x) ternario_(isempty(x), NaN, x);
        sg_.cero_deriva_A = nn0_(v_('cero_deriva_A')); sg_.n_prom = nn0_(v_('n_prom'));
        sg_.avance = [nn0_(v_('avance_min')) nn0_(v_('avance_max'))];
        if ~isnan(sg_.cero_deriva_A)
            fprintf('Segmento %d: cero %+.3f A respecto del anterior; %d muestras por medicion; ADC %d-%d muestras por periodo\n', ...
                s_, sg_.cero_deriva_A, sg_.n_prom, sg_.avance(1), sg_.avance(2));
        end
    end
    if es_pi_
        sg_.v_bornes(:) = NaN; sg_.a1_V(:) = NaN; sg_.tarde = v_('tarde'); sg_.holgura_us = v_('holgura_us');
        nn_ = @(x) ternario_(isempty(x), NaN, x);     % sketches anteriores no informan estos campos
        sg_.tarde_sat = nn_(v_('tarde_sat')); sg_.periodos_sat = nn_(v_('periodos_sat'));
        sg_.holgura_libre_us = nn_(v_('holgura_libre_us'));
    end
    if isempty(cap.seg), cap.seg = sg_; else, cap.seg(end+1) = sg_; end
    if es_pi_
        nc_ = min(numel(u_), floor(numel(i_)/POR_CMD_));
        rr_ = repelem(u_(1:nc_) * cv.I_FS, POR_CMD_); ii_ = i_(1:nc_*POR_CMD_);
        fprintf(['Segmento %d/%d (PI): |I| max %.2f A; error rms respecto de I* %.3f A; calculo tarde en %d ' ...
            'periodos (%g con la salida saturada; saturada en %g periodos), holgura minima %.1f us ' ...
            '(sin saturar %.1f us)%s\n'], s_, cv.segmentos, max(abs(i_)), ...
            sqrt(mean((ii_(POR_CMD_+1:end) - rr_(POR_CMD_+1:end)).^2)), sg_.tarde, sg_.tarde_sat, ...
            sg_.periodos_sat, sg_.holgura_us, sg_.holgura_libre_us, ...
            ternario_(sg_.disparo, '  CORTE', ''));
        if sg_.disparo, warning('Salto el corte de %.1f A: se detiene el ensayo (revisar cv.signo_acs).', cv.corte); break; end
        if s_ < cv.segmentos, pause(cv.pausa); end
        continue
    end
    % Diagnostico: corriente al final de cada comando frente a la esperada con el eje trabado
    % (D efectivo * Vbus / R) y tension en bornes frente a D efectivo * Vbus
    nc_ = min(numel(ocr_), floor(numel(i_)/POR_CMD_));
    D_ = Dobj_(1:nc_); n4_ = max(1, round(POR_CMD_/4));
    iend_ = arrayfun(@(j) mean(i_(POR_CMD_*j + (POR_CMD_-n4_+1:POR_CMD_))), 0:nc_-1)';
    q2_ = abs(D_) > 0.01;
    txt_ = '';
    if any(q2_)
        rI_ = sum(iend_(q2_).*sign(D_(q2_))) / sum(abs(D_(q2_))*vb_/cv.R_mapeo);
        txt_ = sprintf('I medida / esperada = %.2f', abs(rI_));
        if rI_ < 0, txt_ = [txt_ ' (el ACS712 mide con el signo opuesto; Comparar_Vuelo lo invierte)']; end
        ok_ = q2_ & ~isnan(v_bornes_(1:nc_));
        if any(ok_)
            txt_ = sprintf('%s, bornes / (D*Vbus) = %.2f', txt_, sum(abs(v_bornes_(ok_))) / sum(abs(D_(ok_))*vb_));
        end
        if any(iend_(D_ < -0.01) > 0.05) && any(iend_(D_ > 0.01) > 0.05)
            txt_ = [txt_ '  AVISO: la corriente no cambia de signo con el comando']; %#ok<AGROW>
        end
        if strcmpi(cv.a1,'bornes') && any(sign(D_) == cv.a1_lado & abs(D_) > 0.02) && ...
                max(abs(va1_(sign(D_) == cv.a1_lado & abs(D_) > 0.02))) < 0.1
            txt_ = [txt_ '  AVISO: A1 lee 0 V: revisar cv.a1_lado (borne donde esta el divisor)']; %#ok<AGROW>
        end
    end
    fprintf('Segmento %d/%d: |I| max %.2f A; %s%s%s\n', s_, cv.segmentos, max(abs(i_)), txt_, ...
        ternario_(sg_.disparo, '  CORTE', ''), ternario_(sg_.saturadas > 0, sprintf('  %d muestras recortadas', sg_.saturadas), ''));
    if sg_.disparo, warning('Salto el corte de %.1f A: se detiene el ensayo.', cv.corte); break; end
    if s_ < cv.segmentos, pause(cv.pausa); end
end
clear limpiar_

carpeta_ = fullfile(dir_cv, '..','..','registros','capturas_vuelo');
if ~isfolder(carpeta_), mkdir(carpeta_); end
archivo_vuelo = fullfile(carpeta_, sprintf('vuelo_%s_%s_%s.mat', eje, cap.condicion, cap.fecha));
save(archivo_vuelo, 'cap');
fprintf('Guardado %s\nSiguiente paso: Comparar_Vuelo\n', archivo_vuelo);
clear sp_ l_ s_ u_ ocr_ Dobj_ q_ i_ v_ cab_ apc_ sg_ origen_ carpeta_ Vbus0_ TOP_ OCR_MAX_ N_CMD_ POR_CMD_ Imax_ ...
    kV_ a1_ p_ env_ es_pi_ apc1_ kocr_ kpQ_ kiQ_ awQ_ sp1_ o1_ pr_ cab1_ q1_ im_ rr_ ii_ nn_ es_pico_ vf_med_ vf_fin_ vf_ini_ va1_ vb_ v_bornes_ ok_ lista_ l2_ nc_ D_ iend_ q2_ n4_ txt_ dt_ o_max_ rI_

function [cab, q, a1] = leer_vuelo_(sp)
% Lee la salida de v o w: cabecera "# vuelo ...", lineas "valores;n1;n2" y "FIN"
cab = '';
while ~startsWith(cab, '# vuelo'), cab = strtrim(readline(sp));
    if contains(cab, 'ERROR'), error('%s', cab); end, end
q = []; a1 = zeros(0,2);
while true
    l = strtrim(readline(sp));
    if strcmp(l, 'FIN'), break; end
    p = split(l, ';');
    q = [q, sscanf(p{1}, '%d,')']; %#ok<AGROW>
    a1(end+1,:) = [str2double(p{2}), str2double(p{3})]; %#ok<AGROW>
end
end

function r = ternario_(c, a, b)
if c, r = a; else, r = b; end
end
