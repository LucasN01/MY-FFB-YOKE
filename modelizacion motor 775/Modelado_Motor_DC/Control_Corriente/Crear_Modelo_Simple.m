%% Genera Control_Corriente_Simple.slx: la misma simulacion que Control_Corriente_Medicion.slx,
% ordenada en pocos bloques para leerla facil (pedido del usuario, 2026-11-30).
%
% Nivel superior (lo unico que se ve al abrirlo):
%   Ensayo medido      -> I* pedida, tension que se mando al banco, I medida y velocidad medida
%   Modelo con PI      -> el lazo de corriente completo (controlador, driver + motor, sensor)
%   Modelo sin control -> el mismo driver + motor con el ciclo de trabajo del banco (lazo abierto)
%   Scopes Corriente, Torque y Velocidad (guardan sus datos en sc_corriente, sc_torque y
%   sc_velocidad, que usa Simular_Simple.m)
%
% Los bloques de adentro son COPIAS de Control_Corriente_Medicion.slx (PI, BTS7960 PWM, Motor DC,
% Sensor ACS712 + ADC...), asi que calculan lo mismo. Diferencias con el original:
%   - paso maximo Ts/200 (el original usa Ts/50), por las dos plantas con PWM;
%   - el PI y el lazo abierto se simulan a la vez (en el original se elige con usar_banco);
%   - el lazo abierto no compensa el driver (el pulso del banco ya viene compensado o no), como
%     el original con usar_banco = 1; el PI compensa segun usar_comp, como con usar_banco = 0.
% Parametros: Parametros_Simple.m (lo corre InitFcn si falta). Ni el original ni sus scripts se tocan.
% No pisa un modelo existente: borrarlo o renombrarlo antes de regenerar.

d = fileparts(mfilename('fullpath')); o = 'Control_Corriente_Medicion'; m = 'Control_Corriente_Simple';
f = fullfile(d,[m '.slx']);
if isfile(f), error('Ya existe %s: renombrarlo antes de regenerar.',f); end
if bdIsLoaded(o), close_system(o,0); end
load_system(fullfile(d,[o '.slx'])); load_system('simulink');
new_system(m);
S = 'simulink/';
nuevo = @(sys,src,n,pos,varargin) add_block([S src],[sys '/' n],'Position',pos,varargin{:});
copia = @(sys,n,pos) add_block([o '/' n],[sys '/' n],'Position',pos);

%% 1) Ensayo medido
s = subsistema(m,'Ensayo medido',[40 120 190 300]);
copia(s,'Comando +-1',[30 30 110 60]);
copia(s,'Recorte',[140 30 175 60]);
copia(s,'I_FS',[200 27 250 63]);
copia(s,'2 ms a Ts',[280 30 320 60]);
copia(s,'Ciclo banco',[30 100 110 130]);
copia(s,'x Vbus',[140 100 185 130]);
copia(s,'I medida ACS712',[30 170 110 200]);
nuevo(s,'Sources/From Workspace','Velocidad medida',[30 240 110 270],'VariableName','w_med_ws', ...
    'Interpolate','off','OutputAfterFinalValue','Holding final value','SampleTime','0');
nuevo(s,'Math Operations/Gain','a rpm',[140 238 185 272],'Gain','30/pi');
nuevo(s,'Math Operations/Gain','Kt',[240 200 285 230],'Gain','Km');
salidas(s,{'I* [A]',[380 38 410 52];'v banco [V]',[380 108 410 122];'I medida [A]',[380 168 410 182]
 'T medido [N.m]',[380 208 410 222];'w medida [rpm]',[380 248 410 262]});
con(s,{'Comando +-1/1','Recorte/1';'Recorte/1','I_FS/1';'I_FS/1','2 ms a Ts/1';'2 ms a Ts/1','I* [A]/1'
 'Ciclo banco/1','x Vbus/1';'x Vbus/1','v banco [V]/1';'I medida ACS712/1','I medida [A]/1'
 'I medida ACS712/1','Kt/1';'Kt/1','T medido [N.m]/1';'Velocidad medida/1','a rpm/1';'a rpm/1','w medida [rpm]/1'});
nombrar(s,{'I* [A]','I* pedida';'T medido [N.m]','T medido (Kt I medida)'
 'w medida [rpm]','w medida (FCEM)'});
nota(s,'Datos del ensayo en el banco (Capturar_Vuelo). La velocidad medida es la estimada por FCEM, w = (v - R i - L di/dt)/Ke con la tension en bornes de cada comando de 2 ms (Parametros_Simple.m), hasta tener el AS5600.',[30 300 420 340]);

%% 2) Driver + motor (se usa en los dos modelos): v pedida -> corriente y velocidad
function_driver_motor = @(sys) armar_driver_motor(sys, o, copia, nuevo);

%% 3) Modelo con PI
s = subsistema(m,'Modelo con PI',[300 60 450 180]);
nuevo(s,'Sources/In1','I* [A]',[20 63 50 77]);
c = subsistema(s,'Controlador PI',[120 40 260 140]);
nuevo(c,'Sources/In1','I* [A]',[20 53 50 67]);
nuevo(c,'Sources/In1','I sensor [A]',[20 133 50 147]);
nuevo(c,'Sources/In1','w motor [rad por s]',[20 233 50 247]);
copia(c,'Error',[100 55 120 75]);
copia(c,'PI corriente',[170 40 280 130]);
copia(c,'Retardo calculo',[320 65 360 105]);
copia(c,'Encoder 2 ms',[90 225 140 255]);
copia(c,'w a Ts',[170 225 210 255]);
copia(c,'Ka (FCEM)',[240 222 300 258]);
for b = {'Encoder 2 ms','w a Ts','Ka (FCEM)'}, set_param([c '/' b{1}],'Orientation','right'); end
salidas(c,{'v pedida [V]',[400 78 430 92]});
con(c,{'I* [A]/1','Error/1';'I sensor [A]/1','Error/2';'Error/1','PI corriente/1';'PI corriente/1','Retardo calculo/1'
 'Retardo calculo/1','v pedida [V]/1';'w motor [rad por s]/1','Encoder 2 ms/1';'Encoder 2 ms/1','w a Ts/1'
 'w a Ts/1','Ka (FCEM)/1';'Ka (FCEM)/1','PI corriente/2'});
dm = subsistema(s,'Driver + motor',[320 40 460 140]);
function_driver_motor(dm);
copia(s,'Sensor ACS712 + ADC',[320 200 460 250]);
set_param([s '/Sensor ACS712 + ADC'],'Orientation','left');
nuevo(s,'Math Operations/Gain','Kt',[540 100 585 130],'Gain','Km');
nuevo(s,'Math Operations/Gain','a rpm',[540 160 585 190],'Gain','30/pi');
salidas(s,{'I [A]',[640 48 670 62];'Torque [N.m]',[640 108 670 122];'w [rpm]',[640 168 670 182]});
con(s,{'I* [A]/1','Controlador PI/1';'Controlador PI/1','Driver + motor/1';'Driver + motor/1','Sensor ACS712 + ADC/1'
 'Sensor ACS712 + ADC/1','Controlador PI/2';'Driver + motor/2','Controlador PI/3';'Driver + motor/1','I [A]/1'
 'Driver + motor/1','Kt/1';'Kt/1','Torque [N.m]/1';'Driver + motor/2','a rpm/1';'a rpm/1','w [rpm]/1'});
nombrar(s,{'I [A]','I modelo con PI';'Torque [N.m]','T modelo con PI';'w [rpm]','w modelo con PI'});

%% 4) Modelo sin control (lazo abierto con el ciclo del banco)
s = subsistema(m,'Modelo sin control',[300 240 450 360]);
nuevo(s,'Sources/In1','v banco [V]',[20 63 50 77]);
dm = subsistema(s,'Driver + motor',[120 40 260 140]);
function_driver_motor(dm);
set_param([dm '/BTS7960 PWM/usar_comp'],'Value','0');   % el pulso del banco ya viene compensado (o no)
nuevo(s,'Math Operations/Gain','Kt',[330 100 375 130],'Gain','Km');
nuevo(s,'Math Operations/Gain','a rpm',[330 160 375 190],'Gain','30/pi');
salidas(s,{'I [A]',[430 48 460 62];'Torque [N.m]',[430 108 460 122];'w [rpm]',[430 168 460 182]});
con(s,{'v banco [V]/1','Driver + motor/1';'Driver + motor/1','I [A]/1';'Driver + motor/1','Kt/1'
 'Kt/1','Torque [N.m]/1';'Driver + motor/2','a rpm/1';'a rpm/1','w [rpm]/1'});
nombrar(s,{'I [A]','I modelo sin control';'Torque [N.m]','T modelo sin control';'w [rpm]','w modelo sin control'});

%% 5) Nivel superior: los tres bloques y tres scopes (cada scope guarda sus datos en sc_*)
set_param([m '/Ensayo medido'],'Position',[40 90 190 390]);
set_param([m '/Modelo con PI'],'Position',[300 60 450 170]);
set_param([m '/Modelo sin control'],'Position',[300 280 450 390]);
nuevo(m,'Sinks/Scope','Corriente',[640 50 690 150],'NumInputPorts','4');
nuevo(m,'Sinks/Scope','Torque',[640 200 690 280],'NumInputPorts','3');
nuevo(m,'Sinks/Scope','Velocidad',[640 330 690 410],'NumInputPorts','3');
E = 'Ensayo medido'; P = 'Modelo con PI'; A = 'Modelo sin control';
con(m,{[E '/1'],[P '/1'];[E '/2'],[A '/1']
 [E '/1'],'Corriente/1';[E '/3'],'Corriente/2';[P '/1'],'Corriente/3';[A '/1'],'Corriente/4'
 [E '/4'],'Torque/1';[P '/2'],'Torque/2';[A '/2'],'Torque/3'
 [E '/5'],'Velocidad/1';[P '/3'],'Velocidad/2';[A '/3'],'Velocidad/3'});
% La leyenda del scope usa el nombre del cable que le llega (el nombre propagado no alcanza)
nombres = {E,1,'I* pedida';E,3,'I medida';E,4,'T medido';E,5,'w medida (FCEM)'
 P,1,'I con PI';P,2,'T con PI';P,3,'w con PI';A,1,'I sin control';A,2,'T sin control';A,3,'w sin control'};
for k = 1:size(nombres,1)
    ph = get_param([m '/' nombres{k,1}],'PortHandles');
    set_param(get_param(ph.Outport(nombres{k,2}),'Line'),'Name',nombres{k,3});
end
scope(m,'Corriente','Corriente [A]','sc_corriente');
scope(m,'Torque','Torque en el eje del motor [N.m]','sc_torque');
scope(m,'Velocidad','Velocidad del motor [rpm]','sc_velocidad');
nota(m,['Correr Parametros_Simple (lo hace InitFcn si falta) y simular; Simular_Simple.m hace lo mismo y grafica. ' ...
    'Elegir captura y segmento con archivo_vuelo y segmento antes de Parametros_Simple.'],[40 20 600 50]);

%% Solver y parametros: los del original
for p = {'SolverType','Solver','MaxStep','RelTol','StopTime'}
    set_param(m,p{1},get_param(o,p{1}));
end
% Con dos plantas con PWM en el mismo modelo, el paso lo fija sobre todo la del PI, y con Ts/50
% los flancos del PWM del lazo abierto quedan mal ubicados (0,03 A rms de diferencia con el
% original en vacio). Con Ts/200 la diferencia baja a 0,0025 A rms (unos 30 s por segmento).
set_param(m,'MaxStep','Ts/200');
set_param(m,'ReturnWorkspaceOutputs','off','SignalLogging','off', ...
    'InitFcn','if ~exist(''w_med_ws'',''var'') || ~exist(''duty_ws'',''var'') || ~exist(''Kp'',''var''), Parametros_Simple; end');
save_system(m,f); fprintf('Creado %s\n',f);
close_system(m,0); close_system(o,0);

%% Funciones
function armar_driver_motor(dm, o, copia, nuevo)
% v pedida -> BTS7960 PWM -> Motor DC (con carga T_L y J_L) -> corriente y velocidad
borrar_contenido(dm);
nuevo(dm,'Sources/In1','v pedida [V]',[20 73 50 87]);
copia(dm,'BTS7960 PWM',[100 50 200 110]);
copia(dm,'Motor DC',[260 40 370 200]);
copia(dm,'T_L en el eje',[20 140 100 166]);
copia(dm,'1 sobre N',[130 138 180 168]);
copia(dm,'J_L reflejada',[100 190 190 214]);
nuevo(dm,'Sinks/Out1','I [A]',[430 58 460 72]);
nuevo(dm,'Sinks/Out1','w [rad por s]',[430 113 460 127]);
nuevo(dm,'Sinks/Terminator','theta',[430 160 450 180]);
con(dm,{'v pedida [V]/1','BTS7960 PWM/1';'BTS7960 PWM/1','Motor DC/1';'T_L en el eje/1','1 sobre N/1'
 '1 sobre N/1','Motor DC/2';'J_L reflejada/1','Motor DC/3';'Motor DC/1','I [A]/1';'Motor DC/2','w [rad por s]/1'
 'Motor DC/3','theta/1'});
end

function s = subsistema(padre, n, pos)
s = [padre '/' n];
add_block('simulink/Ports & Subsystems/Subsystem', s, 'Position', pos);
borrar_contenido(s);
end

function salidas(s, lista)
for k = 1:size(lista,1)
    add_block('simulink/Sinks/Out1',[s '/' lista{k,1}],'Position',lista{k,2});
end
end

function borrar_contenido(s)
delete_line(find_system(s,'FindAll','on','SearchDepth',1,'Type','line'));
b = find_system(s,'SearchDepth',1,'Type','block');
for k = 1:numel(b), if ~strcmp(b{k},s), delete_block(b{k}); end, end
end

function con(sys, w)
for k = 1:size(w,1), add_line(sys,w{k,1},w{k,2},'autorouting','smart'); end
end

function nombrar(s, lista)
% Nombra la senal que llega a cada puerto de salida del subsistema s. El nombre se ve adentro
% del subsistema y se propaga hasta la leyenda del scope (afuera los cables quedan sin rotulo).
for k = 1:size(lista,1)
    ph = get_param([s '/' lista{k,1}], 'PortHandles');
    set_param(get_param(ph.Inport(1), 'Line'), 'Name', lista{k,2});
end
end

function scope(sys, n, titulo, variable)
c = get_param([sys '/' n], 'ScopeConfiguration');
c.LayoutDimensions = [1 1];      % todas las senales en el mismo grafico
c.ShowLegend = true; c.ShowGrid = true; c.Title = titulo;
% Guarda lo que muestra en el workspace (variable sc_*: time y signals(k).values, por puerto)
c.DataLogging = true; c.DataLoggingVariableName = variable;
c.DataLoggingSaveFormat = 'StructureWithTime';
c.DataLoggingLimitDataPoints = false; c.DataLoggingDecimateData = false;
end

function nota(sys, texto, pos)
try
    a = Simulink.Annotation([sys '/nota']); a.Text = texto; a.Position = pos;
catch
end
end
