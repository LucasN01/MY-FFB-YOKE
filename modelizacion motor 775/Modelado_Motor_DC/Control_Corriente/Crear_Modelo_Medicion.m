%% Genera Control_Corriente_Medicion.slx: copia de Control_Corriente_FFB.slx para el banco
% Agrega a la copia (el original no se toca):
%   - "Banco o PI": usar_banco = 1 aplica al puente el mismo ciclo de trabajo que se mando al
%     banco (duty_ws * Vbus, lazo abierto); usar_banco = 0 deja el PI como en el original.
%   - "I medida ACS712": la corriente medida (imed_ws) entra al Scope junto con la simulada.
%   - "Par motor": par estimado Kt*I con la corriente simulada y con la medida (sin reductora:
%     es el par en el eje del motor; con el eje trabado es el par que hace el motor).
%   - El comando entra con paso Ts: en el original el Rate Transition de 2 ms a Ts atrasa I*
%     un comando entero (2 ms), lo que no cambia Verificar_Control (mide contra ese I*) pero si
%     la comparacion con el banco, donde el comando rige desde su instante.
% No pisa un modelo existente: borrarlo o renombrarlo antes de regenerar.
d = fileparts(mfilename('fullpath')); o = 'Control_Corriente_FFB'; m = 'Control_Corriente_Medicion';
f = fullfile(d,[m '.slx']);
if isfile(f), error('Ya existe %s: renombrarlo antes de regenerar.',f); end
if bdIsLoaded(o), close_system(o,0); end
load_system(fullfile(d,[o '.slx']));
save_system(o, f);                 % el modelo cargado pasa a llamarse m; el original queda igual
load_system('simulink');
S = 'simulink/';
A = @(src,n,pos,varargin) add_block([S src],[m '/' n],'Position',pos,varargin{:});

% Salida del PI (Retardo calculo): se desconecta y pasa por el selector
ph = get_param([m '/Retardo calculo'],'PortHandles');
delete_line(get_param(ph.Outport(1),'Line'));
A('Sources/From Workspace','Ciclo banco',[420 40 500 70],'VariableName','duty_ws','Interpolate','off', ...
    'OutputAfterFinalValue','Holding final value','SampleTime','Ts');
set_param([m '/Comando +-1'],'SampleTime','Ts');   % sin el atraso de 2 ms del Rate Transition
A('Math Operations/Gain','x Vbus',[530 40 575 70],'Gain','Vbus');
A('Sources/Constant','usar_banco',[530 95 575 115],'Value','usar_banco');
A('Signal Routing/Switch','Banco o PI',[600 40 630 230],'Criteria','u2 ~= 0','ZeroCross','off');
set_param([m '/BTS7960 PWM'],'Position',[650 165 735 225]);

% Corriente medida y par estimado
A('Sources/From Workspace','I medida ACS712',[1000 120 1080 150],'VariableName','imed_ws', ...
    'Interpolate','off','OutputAfterFinalValue','Holding final value','SampleTime','0');
set_param([m '/Mux corrientes'],'Inputs','4');
A('Math Operations/Gain','Kt medida',[1110 120 1155 150],'Gain','Km');
A('Signal Routing/Mux','Mux par',[1190 100 1195 160],'Inputs','2');
A('Sinks/Scope','Par motor',[1240 110 1280 150]);
A('Sinks/To Workspace','a T_motor_med',[1190 190 1290 216],'VariableName','T_motor_med','SaveFormat','Timeseries');
A('Sinks/To Workspace','a T_motor_sim',[1080 20 1180 46],'VariableName','T_motor_sim','SaveFormat','Timeseries');

con(m,{'Ciclo banco/1','x Vbus/1';'x Vbus/1','Banco o PI/1';'usar_banco/1','Banco o PI/2'
 'Retardo calculo/1','Banco o PI/3';'Banco o PI/1','BTS7960 PWM/1';'Banco o PI/1','Scope control/2'
 'Banco o PI/1','a V_motor/1'
 'I medida ACS712/1','Mux corrientes/4';'I medida ACS712/1','Kt medida/1'
 'Kt/1','Mux par/1';'Kt medida/1','Mux par/2';'Mux par/1','Par motor/1'
 'Kt medida/1','a T_motor_med/1';'Kt/1','a T_motor_sim/1'});

try   % nota visible en el diagrama
    a = Simulink.Annotation([m '/usar_banco = 1: lazo abierto con el ciclo del banco (comparar con la medida). usar_banco = 0: PI. Correr Parametros_Medicion antes (lo hace InitFcn si falta).']);
    a.Position = [20 20 400 60];
catch
end
set_param(m,'InitFcn', ...
    'if ~exist(''Kp'',''var'') || ~exist(''duty_ws'',''var'') || ~exist(''imed_ws'',''var''), Parametros_Medicion; end');
save_system(m,f); fprintf('Creado %s\n',f);
close_system(m,0);

function con(sys,w)
    for k=1:size(w,1), add_line(sys,w{k,1},w{k,2},'autorouting','smart'); end
end
