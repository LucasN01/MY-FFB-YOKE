function [p, origen] = parametros_motor(nombre)
% Parametros guardados de un motor (o motor + reductora), sin correr Parametros_Motor_FFB.
%   nombre: 'ROLL', 'PITCH', 'ROLL_REDUCTORA', 'PITCH_REDUCTORA', ...
%   p:      struct con R_motor, R, L, Ka, J, B, Tc (y N, J_motor... si es con reductora)
%   origen: archivo del que salieron, o '' si no hay ninguno
% Busca registros/capturas_<nombre>/parametros_<NOMBRE>.mat (lo que deja
% Caracterizar_Motor.m). ROLL (motor solo) no tiene archivo: sus valores estan escritos en
% Parametros_Motor_FFB.m y se leen de ahi (la parte anterior a "%% Motor a simular").
% Si no hay nada, devuelve p = [] (quien llama decide si usa los de ROLL).
nombre = upper(nombre);
dir_ = fileparts(mfilename('fullpath'));
if strcmp(nombre, 'ROLL')
    txt_ = fileread(fullfile(dir_, 'Parametros_Motor_FFB.m'));
    eval(txt_(1:strfind(txt_, '%% Motor a simular') - 1));
    p = struct('R_motor', R_motor, 'R', R, 'L', L, 'Ka', Ka, 'J', J, 'B', B, 'Tc', Tc);
    origen = 'Parametros_Motor_FFB.m';
    return
end
f_ = fullfile(carpeta_registros(), ['capturas_' lower(nombre)], ['parametros_' nombre '.mat']);
if isfile(f_)
    S_ = load(f_, 'p'); p = S_.p; origen = f_;
else
    p = []; origen = '';
end
end
