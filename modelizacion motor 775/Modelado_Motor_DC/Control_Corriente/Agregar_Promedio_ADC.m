function Agregar_Promedio_ADC(m)
%% Agrega al bloque "Sensor ACS712 + ADC" del modelo m la medicion promediada (1/12/2026)
% Con prom_adc = 1 la corriente medida es la media de la tension del divisor en el periodo
% de PWM que termina en el instante de muestreo (integral muestreada y diferencia / Ts), como
% hace el ADC continuo de captura_vuelo_pico2.ino. Con prom_adc = 0, una muestra (como antes).
% El ruido se suma despues: ruido_A es el de una muestra y con el promedio se divide por
% sqrt(n_prom) (ruido blanco: estimacion a verificar en el banco).
% Uso: Agregar_Promedio_ADC('Control_Corriente_FFB') con el modelo cargado o en la carpeta.
% Si ya lo tiene, no hace nada. Guarda el modelo.
if ~bdIsLoaded(m), load_system(fullfile(fileparts(mfilename('fullpath')), [m '.slx'])); end
s = [m '/Sensor ACS712 + ADC'];
if getSimulinkBlockHandle([s '/Una o promedio']) > 0, fprintf('%s ya tiene el promedio\n', m); return; end
S = 'simulink/'; B = @(src,n,pos,varargin) add_block([S src],[s '/' n],'Position',pos,varargin{:});
delete_line(s, 'Muestreo/1', 'Suma/1');
B('Continuous/Integrator','Integral',[265 205 305 235]);
B('Discrete/Zero-Order Hold','Muestreo integral',[330 205 370 235],'SampleTime','Ts');
B('Discrete/Discrete Transfer Fcn','Media del periodo',[395 200 455 240],'Numerator','[1 -1]/Ts','Denominator','[1 0]','SampleTime','Ts');
B('Math Operations/Bias','Cero promedio',[480 205 520 235],'Bias','V0_acs*k_div');
B('Sources/Constant','prom_adc',[330 260 370 280],'Value','prom_adc');
B('Signal Routing/Switch','Una o promedio',[560 50 590 250],'Criteria','u2 > Threshold','Threshold','0.5');
set_param([s '/Suma'],'Position',[620 60 640 80]);
p = get_param([s '/Rango 0-3.3 V'],'Position'); set_param([s '/Rango 0-3.3 V'],'Position',p + [210 0 210 0]);
for b = {'ADC 12 bits','Resta cero','a amperes','i medida'}
    p = get_param([s '/' b{1}],'Position'); set_param([s '/' b{1}],'Position',p + [210 0 210 0]);
end
set_param([s '/Ruido'],'Position',[560 280 600 310], ...
    'Variance','(ruido_A*k_acs*k_div)^2/(1+prom_adc*(n_prom-1))');
add_line(s,'Divisor 4.7k 6.8k 2.2nF/1','Integral/1','autorouting','on');
add_line(s,'Integral/1','Muestreo integral/1','autorouting','on');
add_line(s,'Muestreo integral/1','Media del periodo/1','autorouting','on');
add_line(s,'Media del periodo/1','Cero promedio/1','autorouting','on');
add_line(s,'Cero promedio/1','Una o promedio/1','autorouting','on');
add_line(s,'prom_adc/1','Una o promedio/2','autorouting','on');
add_line(s,'Muestreo/1','Una o promedio/3','autorouting','on');
add_line(s,'Una o promedio/1','Suma/1','autorouting','on');   % entrada 1 (promedio) si prom_adc > 0,5
save_system(m); fprintf('%s: medicion promediada agregada\n', m);
end
