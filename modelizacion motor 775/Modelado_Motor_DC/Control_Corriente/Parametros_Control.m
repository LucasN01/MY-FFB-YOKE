%% Parametros y calculo del lazo de corriente (modelo Control_Corriente_FFB.slx)
% Correr este script antes de simular; despues se puede cambiar cualquier variable
% en el workspace (Kp, Ki, I_FS, usar_conmutado...) y volver a simular.

%% 1) Que se simula
if ~exist('eje','var'), eje = 'ROLL'; end   % 'ROLL' o 'PITCH'
eje_trabado    = true;    % true = rotor trabado; false = rotor libre
usar_conmutado = 1;       % 1 = PWM conmutado; 0 = tension promediada (k_PWM del apunte, mas rapido)
usar_FCEM      = 0;       % 1 = prealimentar Ka*w con la velocidad del encoder
antiwindup     = 1;       % 1 = recalculo; 0 = sin anti-windup
ruido_A        = 0.05;    % A rms del ACS712 en una muestra del ADC (supuesto); 0 = sin ruido
prom_adc       = 0;       % 1 = corriente = media del periodo de PWM (ADC continuo de la Pico 2); 0 = una muestra
n_prom         = 6;       % muestras de cada canal por periodo con el promedio (ruido / sqrt(n_prom))
t_perdido      = 0;       % s de pulso que pierde el driver por periodo, ademas de la curva medida
usar_driver    = 1;       % 1 = curva medida del BTS7960 (driver_bts7960.m); 0 = driver ideal
usar_comp      = 1;       % 1 = el controlador compensa la curva (pide el pulso que da el efectivo buscado)
comp_desfase_us = 0;      % us que la tabla de compensacion se aparta del driver real (robustez)
if ~exist('fs_pwm','var') || isempty(fs_pwm), fs_pwm = 20e3; end   % Hz del PWM (y del lazo)

%% 2) Motor: se leen de Parametros_Motor_FFB.m (solo la parte de valores medidos)
dir_ = fileparts(mfilename('fullpath'));
txt_ = fileread(fullfile(dir_,'..','Modelizacion','Parametros_Motor_FFB.m'));
eval(txt_(1:strfind(txt_,'%% Motor a simular')-1));
if strcmpi(eje,'PITCH')
    f_ = fullfile(dir_,'..','..','registros','capturas_pitch','parametros_PITCH.mat');
    if isfile(f_), S_ = load(f_,'p'); p_ = S_.p;
        J=p_.J; B=p_.B; Tc=p_.Tc; Ka=p_.Ka; Km=Ka; R=p_.R; L=p_.L;
    else, warning('PITCH sin caracterizar: se usan los valores de ROLL.'); end
    N_red = 19.2; I_FS = 4;                 % I_FS: hipotesis a validar
else
    N_red = 13.7; I_FS = 5;                 % I_FS: hipotesis a validar
end
% Con la reductora caracterizada (Caracterizar_Motor.m, cm.reductora = true), J, Tc y B son
% los del conjunto vistos desde el motor: ya incluyen la reductora y lo montado en la
% salida, de modo que J_eje (mas abajo) tiene que quedar en 0. R, L y Ka siguen siendo las
% del motor solo.
f_ = fullfile(dir_,'..','..','registros',['capturas_' lower(eje) '_reductora'],['parametros_' upper(eje) '_REDUCTORA.mat']);
con_reductora = isfile(f_);
if con_reductora
    S_ = load(f_,'p'); p_ = S_.p;
    J=p_.J; B=p_.B; Tc=p_.Tc; Ka=p_.Ka; Km=Ka; R=p_.R; L=p_.L; N_red = p_.N;
    fprintf('%s: J, Tc y B del conjunto con reductora 1:%g (%s).\n', eje, N_red, f_);
end
clear f_ S_ p_
% R y L del lazo de corriente (roll): ensayo en banco con escalones de 20 ms y el eje trabado
% (2026-11-29, registros/capturas_vuelo/vuelo_ROLL_trabado_20261129_230648; tesis cap. 13,
% "Ensayo en banco"). R = tension en bornes / corriente, asi que no incluye la perdida del
% driver, que esta en la curva medida (driver_bts7960.m). L varia de 0,8 a 1,3 mH segun la
% corriente; 0,936 mH es el ajuste global. Los 0,869 ohm y 0,50 mH de Parametros_Motor_FFB.m
% (circuito con driver ajustado con D*Vbus, y LCR a 10 kHz) quedan como valores anteriores.
% usar_RL_banco = 0 vuelve a ellos.
if ~exist('usar_RL_banco','var') || isempty(usar_RL_banco), usar_RL_banco = 1; end
R_banco = 0.916; L_banco = 0.936e-3;
if usar_RL_banco && strcmpi(eje,'ROLL'), R = R_banco; L = L_banco; end

%% 3) Convertidor, muestreo y sensor
Vbus = 24; Dmax = 220/255; Vmax = Dmax*Vbus; % techo de PWM del firmware
cmd_max = 220/255;                           % recorte del comando (SIMCONNECT_EXTRA_LIMIT)
fs = fs_pwm; Ts = 1/fs;                      % PWM centrado y lazo de corriente
Ts_cmd = 2e-3;                               % lazo de efectos
k_acs = 0.1; V0_acs = 2.5;                   % ACS712-20A
k_div = 6.8/(4.7+6.8);                       % divisor 4.7k / 6.8k
tau_div = (4.7e3*6.8e3/(4.7e3+6.8e3))*2.2e-9;% filtro con 2.2 nF
lsb_adc = 3.3/4096;
t_adc = tau_div;                              % la muestra se toma t_adc despues del centro del tiempo apagado (compensa el RC)

J_eje = 0;                                   % kg m^2, inercia de reductora + mando en el eje de salida (sin medir)
tl_ws = [0 0];                               % [t, par externo en el eje de salida, N m]; + se opone al giro +

%% 4) Calculo del PI (apunte 7.9.4.1; con la salida en volts k_PWM = 1)
fc = min(1000, fs/20);  wc = 2*pi*fc;        % cruce: fs/20 (1 kHz a 20 kHz)

% Driver: curvas en ciclo de trabajo (t*fs). Planta: pedido -> efectivo. Compensacion (en el
% controlador): efectivo buscado -> pedido, con la tabla corrida comp_desfase_us.
[ton_, tef_] = driver_bts7960(fs);
drv_D_on = ton_*1e-6*fs;  drv_D_ef = tef_*1e-6*fs;
ton_c_ = ton_ + comp_desfase_us; ton_c_(1) = 0;
comp_D_in  = [0, 1e-3*1e-6*fs, tef_(3:end)*1e-6*fs];      % efectivo buscado (estrictamente creciente)
comp_D_out = [0, ton_c_(2:end)*1e-6*fs];                    % pulso a pedir
comp_D_out = min(comp_D_out, 1);
clear ton_ tef_ ton_c_
tau_e = L/R;                                 % polo que cancela el cero del PI (ec. 7.68)
Ki = wc*R;                                   % ec. 7.71
Kp = tau_e*Ki;                               % ec. 7.68

G_cont = tf(1,[L R]);  C_cont = tf([Kp Ki],[1 0]);              % para margin/bode/sisotool
z_ = tf('z',Ts);
L_disc = pid(Kp,Ki,0,0,Ts)*c2d(G_cont,Ts,'zoh')/z_;             % con 1 periodo de calculo
[~,PM_cont] = margin(C_cont*G_cont);
[GM_d,PM_d,~,wc_d] = margin(L_disc);
fprintf('%s: tau_e=%.3f ms  Kp=%.3f V/A  Ki=%.0f V/(A s)  PM continuo=%.0f  PM discreto=%.1f (%.0f Hz)  GM=%.1f dB\n',...
    eje,tau_e*1e3,Kp,Ki,PM_cont,PM_d,wc_d/2/pi,20*log10(GM_d));
% Planta = diseno. Con usar_RL_banco = 0 (valores anteriores), la R de diseno (0,869 ohm,
% ajustada con D*Vbus) incluye la perdida del driver: si ademas se modela la curva del driver,
% la planta usa la R del motor solo (0,66 ohm) y el PI conserva las ganancias de diseno.
R_disenio = R;
if ~usar_RL_banco && usar_driver && exist('R_motor','var') && ~strcmpi(eje,'PITCH'), R = R_motor; end

%% 5) Comando de prueba: [tiempo, valor -1..+1], un valor cada 2 ms
rng(1);
esc_ = [0 1 1 -1 -1 1 1 0 0 .05 .05 -.05 -.05 0 0];              % escalones grandes y chicos
az_  = 2*rand(1,20)-1;                                           % al azar cada 2 ms
val_ = [esc_ az_ 0]';
cmd_ws = [(0:numel(val_)-1)'*Ts_cmd, val_];
t_fin_control = numel(val_)*Ts_cmd;
clear dir_ txt_ f_ S_ p_ z_ esc_ az_ val_
