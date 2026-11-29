function r = carpeta_registros()
% Ruta absoluta de "modelizacion motor 775/registros", calculada desde la ubicacion de este
% archivo (Modelado_Motor_DC/Modelizacion): los scripts funcionan desde cualquier carpeta.
r = fullfile(fileparts(mfilename('fullpath')), '..', '..', 'registros');
end
