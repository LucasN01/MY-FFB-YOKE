%% Simula Control_Corriente_Simple.slx y grafica corriente, torque y velocidad
% Antes se puede fijar archivo_vuelo y segmento (si no, la captura mas reciente, segmento 1).
% Medido contra modelo con PI y modelo sin control (lazo abierto con el ciclo del banco).
% Los datos salen de los scopes del modelo (sc_corriente, sc_torque, sc_velocidad).
Parametros_Simple;
sim('Control_Corriente_Simple');

az = [0 0.45 0.74]; na = [0.85 0.33 0.10]; gr = [0.47 0.67 0.19]; ne = [0 0 0];
t_ss = @(s) s.time*1e3;  y_ss = @(s,k) s.signals(k).values;
figure('Name','Control de corriente: medido y modelo','Color','w');
subplot(3,1,1); hold on; grid on
plot(t_ss(sc_corriente), y_ss(sc_corriente,1), '--', 'Color', ne);
plot(t_ss(sc_corriente), y_ss(sc_corriente,2), '-', 'Color', az);
plot(t_ss(sc_corriente), y_ss(sc_corriente,3), '-', 'Color', na);
plot(t_ss(sc_corriente), y_ss(sc_corriente,4), '-', 'Color', gr);
ylabel('Corriente [A]'); legend('I* pedida','Medida','Modelo con PI','Modelo sin control','Location','best');
subplot(3,1,2); hold on; grid on
plot(t_ss(sc_torque), y_ss(sc_torque,1)*1e3, '-', 'Color', az);
plot(t_ss(sc_torque), y_ss(sc_torque,2)*1e3, '-', 'Color', na);
plot(t_ss(sc_torque), y_ss(sc_torque,3)*1e3, '-', 'Color', gr);
ylabel('Torque motor [mN\cdotm]'); legend('Medido (K_t I)','Modelo con PI','Modelo sin control','Location','best');
subplot(3,1,3); hold on; grid on
plot(t_ss(sc_velocidad), y_ss(sc_velocidad,1), '-', 'Color', az, 'LineWidth', 1.2);
plot(t_ss(sc_velocidad), y_ss(sc_velocidad,2), '-', 'Color', na);
plot(t_ss(sc_velocidad), y_ss(sc_velocidad,3), '-', 'Color', gr);
ylabel('Velocidad [rpm]'); xlabel('Tiempo [ms]');
legend('Medida (FCEM, por comando)','Modelo con PI','Modelo sin control','Location','best');
clear az na gr ne t_ss y_ss
