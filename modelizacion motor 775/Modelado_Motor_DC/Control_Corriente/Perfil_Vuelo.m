function [u, origen] = Perfil_Vuelo(tipo, n, eje, semilla, cmd_max, sentido)
% sentido: 0 (o sin dar) = comandos con los dos signos; +1 o -1 = un solo sentido (para el
% eje trabado solo de un lado): 'vuelo' y 'escalones' toman el valor absoluto, y 'exigente'
% usa escalones de 0 a cmd_max, de 0,05 y azar entre 0 y cmd_max.
% Comandos de fuerza de -1 a +1, uno cada 2 ms (lo que el lazo de efectos le pide al motor).
%   tipo 'vuelo'     : parte lenta tomada de un vuelo real registrado (ensayos/*_vuelo1/pico.csv,
%                      columna cmd_roll o cmd_pitch, registrada cada ~47 ms e interpolada a 2 ms)
%                      mas un buffet SINTETICO con las frecuencias del firmware (8, 13 y 15 Hz,
%                      SimEffects.h), porque el registro no tiene el detalle de 2 ms.
%   tipo 'exigente'  : peor caso: escalones de +-cmd_max, inversiones, escalones de 0,05 y
%                      valores al azar cada 2 ms (como Parametros_Control).
%   tipo 'escalones' : 0, +0.5, 0, -0.5, +cmd_max, -cmd_max, 0.2, ... de 8 ms cada uno.
% n: cantidad de comandos; semilla: para repetir el mismo perfil.
if nargin < 4 || isempty(semilla), semilla = 1; end
if nargin < 5 || isempty(cmd_max), cmd_max = 220/255; end
if nargin < 6 || isempty(sentido), sentido = 0; end
rng(semilla);
t = (0:n-1)' * 2e-3;
switch lower(tipo)
    case 'vuelo'
        lento = []; origen = 'buffet sintetico sobre 0.2*sin(2*pi*0.5*t) (no se encontro el vuelo registrado)';
        f = fullfile(fileparts(mfilename('fullpath')), '..','..','..','ensayos','20261012-220623_vuelo1','pico.csv');
        if isfile(f)
            T = readtable(f, 'VariableNamingRule','preserve');
            c = T.(['cmd_' lower(eje)]); tt = T.sample_time_ms * 1e-3;
            ok = tt > 0 & [true; diff(tt) > 0]; c = c(ok); tt = tt(ok);
            activo = find(abs(c) > 0.05);
            if numel(activo) > 10
                i0 = activo(randi(numel(activo)));
                t0 = tt(i0) - 0.05;
                lento = interp1(tt - t0, c, t, 'linear', 'extrap');
                origen = sprintf('vuelo registrado %s (cmd_%s desde t = %.2f s) + buffet sintetico', ...
                    'ensayos/20261012-220623_vuelo1', lower(eje), t0 - tt(1));
            end
        end
        if isempty(lento), lento = 0.2*sin(2*pi*0.5*t); end
        f_b = [8 13 15]; a_b = 0.06 + 0.10*rand(1,3); fi = 2*pi*rand(1,3);
        buffet = sum(a_b .* sin(2*pi*f_b.*t + fi), 2);
        u = lento + buffet;
    case 'exigente'
        origen = 'exigente: escalones maximos, inversiones, escalones de 0,05 y azar cada 2 ms';
        c = cmd_max;
        if sentido == 0
            base = [0 0 c c -c -c c c 0 0 .05 .05 -.05 -.05 0 0]';
            az = 2*rand(max(n-numel(base),0),1) - 1;
        else
            base = [0 0 c c 0 0 c c .5*c .5*c c c 0 0 .05 .05 0 0]';
            az = rand(max(n-numel(base),0),1);
        end
        u = [base; az * cmd_max];
        u = u(1:n);
    case 'escalones'
        origen = 'escalones de 8 ms';
        niv = [0 .5 0 -.5 1 -1 .2 -.2 .8 0];
        niv(abs(niv) == 1) = sign(niv(abs(niv) == 1)) * cmd_max;
        u = repelem(niv(:), 4); u = repmat(u, ceil(n/numel(u)), 1); u = u(1:n);
    otherwise
        error('Perfil_Vuelo: tipo ''%s'' desconocido (vuelo, exigente o escalones).', tipo);
end
u = max(min(u, cmd_max), -cmd_max);
if sentido ~= 0
    u = sign(sentido) * abs(u);
    origen = [origen sprintf(', un solo sentido (%+d)', sign(sentido))];
end
end
