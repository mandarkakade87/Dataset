function Data_Generation()

    condition_ids = [1, 2, 3, 4, 5, 6];
    num_conditions = length(condition_ids);
    all_runs_cell = cell(num_conditions, 1);

    model_name = 'Base_system';
    load_system(model_name);

    if isempty(get_param([model_name '/TO WORKSPACE SEND/From11'], 'GotoTag'))
        set_param([model_name '/TO WORKSPACE SEND/From11'], 'GotoTag', 'P_SC');
    end

    log_Ts = '0.001';
    set_param([model_name '/TO WORKSPACE SEND/To Workspace'],  'SampleTime', log_Ts);
    set_param([model_name '/TO WORKSPACE SEND/To Workspace1'], 'SampleTime', log_Ts);

    Q_bat_nom = 100;     % Nominal Battery Capacity (Ah)
    C_sc_nom  = 99.5;    % Nominal Supercapacitor Capacitance (F)
    V_sc_max  = 300;     % Rated SC Voltage (V)

    w_state = warning('off', 'Simulink:blocks:TDelayBufferTooSmall');

    for idx = 1:num_conditions
        condition_id = condition_ids(idx);

        switch condition_id
            case 1 % NORMAL OPERATING CONDITION
                cond_name    = 'Normal_Operation';
                init_bat_soc = 80;      % Initial Battery SOC (%)
                init_uc_soc  = 85;      % Initial Supercapacitor SOC (%)
                Q_act        = 95.0;    % Actual Battery Capacity (Ah)
                R_act        = 0.0055;  % Actual Battery Resistance (Ohm)
                C_act        = 92.0;    % Actual Supercapacitor Capacitance (F)
                Rdc_act      = 0.0095;  % Actual Supercapacitor ESR (Ohm)
                base_load_P  = 5000;    % Base 3-Phase Load (W)
                step_load_P  = 5000;    % Step 3-Phase Load (W)
                grid_V       = 11e3;    % Nominal Grid Voltage (V)

            case 2 % CRITICAL CONDITION 1: LOW BATTERY & UC SOC
                cond_name    = 'Critical_Low_SOC';
                init_bat_soc = 51;
                init_uc_soc  = 50;
                Q_act        = 88.0;
                R_act        = 0.0065;
                C_act        = 85.0;
                Rdc_act      = 0.0110;
                base_load_P  = 6500;
                step_load_P  = 5000;
                grid_V       = 11e3;

            case 3 % CRITICAL CONDITION 2: SEVERE OVERLOAD / PEAK DEMAND SURGE
                cond_name    = 'Critical_Peak_Overload';
                init_bat_soc = 75;
                init_uc_soc  = 80;
                Q_act        = 90.0;
                R_act        = 0.0060;
                C_act        = 88.0;
                Rdc_act      = 0.0100;
                base_load_P  = 12000;
                step_load_P  = 10000;
                grid_V       = 11e3;

            case 4 % CRITICAL CONDITION 3: AGED / DEGRADED BATTERY & SUPERCAPACITOR (LOW SOH)
                cond_name    = 'Critical_Aged_Storage_Low_SOH';
                init_bat_soc = 70;
                init_uc_soc  = 70;
                Q_act        = 55.0;
                R_act        = 0.0135;
                C_act        = 40.0;
                Rdc_act      = 0.0220;
                base_load_P  = 6000;
                step_load_P  = 5000;
                grid_V       = 11e3;

            case 5 % CRITICAL CONDITION 4: GRID VOLTAGE SAG (WEAK GRID / 25% DROP)
                cond_name    = 'Critical_Grid_Voltage_Sag';
                init_bat_soc = 75;
                init_uc_soc  = 80;
                Q_act        = 85.0;
                R_act        = 0.0065;
                C_act        = 82.0;
                Rdc_act      = 0.0115;
                base_load_P  = 7000;
                step_load_P  = 5000;
                grid_V       = 0.75 * 11e3;

            case 6 % CRITICAL CONDITION 5: HIGH SOC OVERCHARGE PROTECTION STRESS
                cond_name    = 'Critical_High_SOC_Light_Load';
                init_bat_soc = 96;
                init_uc_soc  = 99;
                Q_act        = 96.0;
                R_act        = 0.0052;
                C_act        = 95.0;
                Rdc_act      = 0.0092;
                base_load_P  = 1000;
                step_load_P  = 500;
                grid_V       = 11e3;

            otherwise
                warning(w_state);
                error('Invalid condition_id: %d. Choose integers between 1 and 6.', condition_id);
        end

        init_sc_volt = V_sc_max * (init_uc_soc / 100);

        set_param([model_name '/Battery'], ...
            'SOC',  num2str(init_bat_soc), ...
            'NomQ', num2str(Q_act), ...
            'MaxQ', num2str(Q_act), ...
            'R',    num2str(R_act));

        set_param([model_name '/Supercapacitor'], ...
            'Ns',    '112', ...
            'Vinit', num2str(init_sc_volt), ...
            'C',     num2str(C_act), ...
            'Rdc',   num2str(Rdc_act));

        set_param([model_name '/Three-Phase Source'], ...
            'Voltage', num2str(grid_V));

        set_param([model_name '/Load/Three-Phase Parallel RLC Load'], ...
            'ActivePower', num2str(base_load_P));

        set_param([model_name '/Load/Three-Phase Parallel RLC Load2'], ...
            'ActivePower', num2str(step_load_P));

        fprintf('[%d/%d] Applying Condition %d (%s) to %s and running simulation...\n', ...
            idx, num_conditions, condition_id, cond_name, model_name);

        simOut = sim(model_name, 'ReturnWorkspaceOutputs', 'on', 'StopTime', '1.0');

        g0_bus  = simOut.get('Graph0');
        g00_bus = simOut.get('Graph00');

        if isstruct(g0_bus)
            g0_fields   = fieldnames(g0_bus);
            t           = double(g0_bus.(g0_fields{1}).Time(:));
            Bat_I       = double(g0_bus.Battery_Current.Data(:));
            SC_V        = double(g0_bus.SC_Voltage.Data(:));
            SC_I        = double(g0_bus.SC_Current.Data(:));
            Battery_SOC = double(g0_bus.Battery_SOC.Data(:));
            UC_SOC      = double(g0_bus.SC_SOC.Data(:));
        else
            t           = double(g0_bus.Time(:));
            g0_mat      = double(g0_bus.Data);
            Bat_I       = g0_mat(:, 2);
            SC_V        = g0_mat(:, 4);
            SC_I        = g0_mat(:, 5);
            Battery_SOC = g0_mat(:, 7);
            UC_SOC      = g0_mat(:, 8);
        end

        if isstruct(g00_bus)
            Grid_demand = double(g00_bus.Power_Demand.Data(:));
            label       = double(g00_bus.Label.Data(:));
        else
            g00_mat     = double(g00_bus.Data);
            Grid_demand = g00_mat(:, end - 1);
            label       = g00_mat(:, end);
        end

        n_samples   = min([length(t), length(Bat_I), length(SC_V), length(SC_I), ...
                           length(Battery_SOC), length(UC_SOC), length(Grid_demand), length(label)]);
        t           = t(1:n_samples);
        Bat_I       = Bat_I(1:n_samples);
        SC_V        = SC_V(1:n_samples);
        SC_I        = SC_I(1:n_samples);
        Battery_SOC = Battery_SOC(1:n_samples);
        UC_SOC      = UC_SOC(1:n_samples);
        Grid_demand = Grid_demand(1:n_samples);
        label       = label(1:n_samples);

        [t, unique_idx] = unique(t, 'stable');
        Bat_I       = Bat_I(unique_idx);
        SC_V        = SC_V(unique_idx);
        SC_I        = SC_I(unique_idx);
        Battery_SOC = Battery_SOC(unique_idx);
        UC_SOC      = UC_SOC(unique_idx);
        Grid_demand = Grid_demand(unique_idx);
        label       = label(unique_idx);
        n_samples   = length(t);

        % Calculate Battery SOH (%) 
        Ah_discharged = abs(cumtrapz(t, Bat_I, 1)) / 3600;
        delta_SOC     = abs(Battery_SOC(1) - Battery_SOC) / 100;
        valid_bat     = delta_SOC > 1e-5;
        Q_est         = repmat(Q_act, n_samples, 1);
        Q_est(valid_bat) = Ah_discharged(valid_bat) ./ delta_SOC(valid_bat);
        Q_est         = min(max(Q_est, 0.3 * Q_bat_nom), Q_bat_nom);
        Battery_SOH   = (Q_est ./ Q_bat_nom) * 100;

        % Calculate Supercapacitor SOH (%) 
        dt        = [diff(t); median(diff(t))];
        dt(dt <= 0) = eps;
        dV_dt     = [diff(SC_V); 0] ./ dt;
        C_est     = repmat(C_act, n_samples, 1);
        active_sc = (abs(SC_I) > 0.5) & (abs(dV_dt) > 0.05);
        C_est(active_sc) = abs(SC_I(active_sc) ./ dV_dt(active_sc));
        C_est     = min(max(C_est, 0.2 * C_sc_nom), C_sc_nom);
        UC_SOH    = (C_est ./ C_sc_nom) * 100;

        % Exclude initial startup transient (t <= 0.25s)
        active_mask = t > 0.25;
        all_runs_cell{idx} = [Battery_SOC(active_mask), UC_SOC(active_mask), ...
                              Battery_SOH(active_mask), UC_SOH(active_mask), ...
                              Grid_demand(active_mask), label(active_mask)];

        fprintf('   -> Collected %d continuous rows from Condition %d.\n', ...
            size(all_runs_cell{idx}, 1), condition_id);
    end

    warning(w_state);

    combined_data = vertcat(all_runs_cell{:});

    base_path = pwd;

    folder_name = fullfile(base_path, "Dataset");
    if ~exist(folder_name, 'dir')
        mkdir(folder_name);
    end
    csv_path = fullfile(folder_name, "simulation_data.csv");

    col_names = ["Battery_SOC", "UC_SOC", "Battery_SOH", "UC_SOH", "Grid_demand", "label"];
    final_table = array2table(combined_data, 'VariableNames', col_names);

    try
        writetable(final_table, csv_path);
    catch ME
        error('Cannot write to %s. Close the file if it is open in Excel and re-run.\nDetails: %s', ...
            csv_path, ME.message);
    end

    ds = datastore(csv_path);
    ds.ReadSize = 'file';
    data1 = read(ds);

    labels = data1(:, "label");
    data1(:, "label") = [];

    for col = 1:width(data1)
        if iscell(data1{:, col}) || isstring(data1{:, col}) || ischar(data1{:, col})
            data1{:, col} = double(categorical(data1{:, col}));
        end
    end

    loader_folder = fullfile(base_path, "data_loader");
    if ~exist(loader_folder, 'dir')
        mkdir(loader_folder);
    end

    Features = table2array(data1);
    Labels = table2array(labels);

    save(fullfile(loader_folder, "Features.mat"), "Features");
    save(fullfile(loader_folder, "Labels.mat"), "Labels");

    fprintf('Success! Combined all %d conditions (%d total rows) and saved under: %s\n', ...
        num_conditions, size(Features, 1), base_path);
end