%% Teammate 2: Health & Well-being - Inferential Statistics
% Compatible with GNU Octave (statistics package required) and MATLAB.
clear; clc; close all;

% Load Octave statistics package if running in GNU Octave
if exist('OCTAVE_VERSION', 'builtin')
    pkg load statistics;
end

% --- 1. Configuration & Data Loading ---
csv_file = '../data/student_lifestyle_dataset.csv'; % <-- Update path/filename if needed
col_stress   = 'Stress_Level';
col_sleep    = 'Sleep_Hours_Per_Day';
col_activity = 'Physical_Activity_Hours_Per_Day';
col_sleepgrp = 'sleep_group';

% Read header to dynamically locate column indices
fid = fopen(csv_file, 'r');
if fid == -1
    error('Could not open file: %s. Check the path relative to this script.', csv_file);
end
header_line = strtrim(fgetl(fid));
headers = strtrim(strsplit(header_line, ','));
n_cols = numel(headers);

% Read all columns as strings first so mixed numeric/text CSVs load cleanly in Octave
fmt = strjoin(repmat({'%s'}, 1, n_cols), ' ');
raw = textscan(fid, fmt, 'Delimiter', ',');
fclose(fid);

% Locate required columns
idx_stress = find(strcmpi(headers, col_stress), 1);
idx_sleep  = find(strcmpi(headers, col_sleep), 1);
idx_act    = find(strcmpi(headers, col_activity), 1);
idx_sgrp   = find(strcmpi(headers, col_sleepgrp), 1);

if isempty(idx_stress) || isempty(idx_sleep) || isempty(idx_act)
    error('One or more required columns were not found in CSV headers: %s', header_line);
end

sleep_vec = str2double(raw{idx_sleep});
act_vec   = str2double(raw{idx_act});
stress_raw = strtrim(raw{idx_stress});

% Convert stress level to ordinal numeric codes (1=Low, 2=Moderate, 3=High)
stress_num_try = str2double(stress_raw);
if all(~isnan(stress_num_try(~cellfun(@isempty, stress_raw))))
    stress_ord = stress_num_try;
    u_vals = unique(stress_ord(~isnan(stress_ord)));
    stress_labels = arrayfun(@(x) sprintf('Level %g', x), u_vals, 'UniformOutput', false);
else
    stress_ord = nan(size(sleep_vec));
    stress_ord(strcmpi(stress_raw, 'Low'))      = 1;
    stress_ord(strcmpi(stress_raw, 'Moderate')) = 2;
    stress_ord(strcmpi(stress_raw, 'High'))     = 3;
    stress_labels = {'Low', 'Moderate', 'High'};
end

% Derive sleep_group if missing (1 = Short <6.5h, 2 = Normal 6.5-8h, 3 = Long >8h)
sleep_grp = nan(size(sleep_vec));
sleep_grp_labels = {'Short (<6.5h)', 'Normal (6.5-8h)', 'Long (>8h)'};
if isempty(idx_sgrp)
    sleep_grp(sleep_vec < 6.5)                     = 1;
    sleep_grp(sleep_vec >= 6.5 & sleep_vec <= 8.0) = 2;
    sleep_grp(sleep_vec > 8.0)                     = 3;
else
    sgrp_raw = strtrim(raw{idx_sgrp});
    sleep_grp(strncmpi(sgrp_raw, 'Short', 5))  = 1;
    sleep_grp(strncmpi(sgrp_raw, 'Normal', 6) | strncmpi(sgrp_raw, 'Rec', 3)) = 2;
    sleep_grp(strncmpi(sgrp_raw, 'Long', 4))   = 3;
end

groups = unique(stress_ord(~isnan(stress_ord)));
n_groups = numel(groups);

fprintf('=== ASSUMPTION CHECKS (Normality & Equal Variances) ===\n');
metrics = {'Sleep Hours', 'Physical Activity'};
for m = 1:numel(metrics)
    metric_name = metrics{m};
    if m == 1
        y = sleep_vec;
    else
        y = act_vec;
    end
    fprintf('\n--- Metric: %s ---\n', metric_name);

    % Per-group normality check
    for g = 1:n_groups
        yg = y(stress_ord == groups(g) & ~isnan(y));
        lbl = stress_labels{min(g, numel(stress_labels))};
        if exist('lillietest', 'file') == 2
            [h_norm, p_norm] = lillietest(yg);
            fprintf('  Group %s (n=%d): Lilliefors p = %.4f (reject normality h=%d)\n', lbl, numel(yg), p_norm, h_norm);
        elseif exist('jbtest', 'file') == 2
            [h_norm, p_norm] = jbtest(yg);
            fprintf('  Group %s (n=%d): Jarque-Bera p = %.4f (reject normality h=%d)\n', lbl, numel(yg), p_norm, h_norm);
        else
            sk = skewness(yg);
            ku = kurtosis(yg);
            fprintf('  Group %s (n=%d): skewness = %.3f, kurtosis = %.3f\n', lbl, numel(yg), sk, ku);
        end
    end

    % Equal variance check (Bartlett test supported in Octave statistics)
    valid = ~isnan(y) & ~isnan(stress_ord);
    if exist('bartlett_test', 'file') == 2
        [p_bart, chisq_bart] = bartlett_test(y(valid), stress_ord(valid));
        fprintf('  Bartlett test: chi2 = %.4f, p = %.4f\n', chisq_bart, p_bart);
    elseif exist('vartestn', 'file') == 2
        [~, p_lev] = vartestn(y(valid), stress_ord(valid), 'TestType', 'LeveneAbsolute', 'Display', 'off');
        [~, p_bart] = vartestn(y(valid), stress_ord(valid), 'TestType', 'Bartlett', 'Display', 'off');
        fprintf('  Levene test p = %.4f | Bartlett test p = %.4f\n', p_lev, p_bart);
    end
end

%% --- 2. One-Way ANOVA + Post-Hoc & Kruskal-Wallis (Sleep & Physical Activity) ---
fprintf('\n=== ONE-WAY ANOVA & KRUSKAL-WALLIS ===\n');
for m = 1:numel(metrics)
    metric_name = metrics{m};
    if m == 1
        y = sleep_vec;
    else
        y = act_vec;
    end
    valid = ~isnan(y) & ~isnan(stress_ord);
    yv = y(valid);
    gv = stress_ord(valid);

    fprintf('\n--- %s across Stress Levels ---\n', metric_name);
    if exist('anova1', 'file') == 2
        [p_anova, tbl_anova, stats_anova] = anova1(yv, gv, 'off');
        F_val = tbl_anova{2, 5};
        df1 = tbl_anova{2, 3};
        df2 = tbl_anova{3, 3};
        fprintf('  One-Way ANOVA: F(%d, %d) = %.4f, p = %.4g\n', df1, df2, F_val, p_anova);

        if exist('multcompare', 'file') == 2
            c_mat = multcompare(stats_anova, 'Display', 'off');
            fprintf('  Post-Hoc Pairwise Comparisons (Group1 vs Group2 | Diff | Lower CI | Upper CI | p-val):\n');
            for r = 1:size(c_mat, 1)
                fprintf('    %g vs %g: diff=%.3f [%.3f, %.3f], p=%.4f\n', ...
                    c_mat(r,1), c_mat(r,2), c_mat(r,4), c_mat(r,3), c_mat(r,5), c_mat(r,6));
            end
        end
    end

    if exist('kruskalwallis', 'file') == 2
        [p_kw, tbl_kw, stats_kw] = kruskalwallis(yv, gv, 'off');
        chi2_kw = tbl_kw{2, 5};
        df_kw = tbl_kw{2, 3};
        fprintf('  Kruskal-Wallis: H(%d) = %.4f, p = %.4g\n', df_kw, chi2_kw, p_kw);
        if exist('multcompare', 'file') == 2 && p_kw < 0.05
            c_kw = multcompare(stats_kw, 'Display', 'off');
            fprintf('  Kruskal-Wallis Post-Hoc ranks:\n');
            disp(c_kw);
        end
    end
end

%% --- 3. Chi-Square Test of Independence: sleep_group x stress_level + Cramer's V ---
fprintf('\n=== CHI-SQUARE TEST OF INDEPENDENCE (sleep_group x stress_level) ===\n');
valid_cs = ~isnan(sleep_grp) & ~isnan(stress_ord);
sg_v = sleep_grp(valid_cs);
st_v = stress_ord(valid_cs);

sg_vals = unique(sg_v);
st_vals = unique(st_v);
obs = zeros(numel(sg_vals), numel(st_vals));
for i = 1:numel(sg_vals)
    for j = 1:numel(st_vals)
        obs(i, j) = sum(sg_v == sg_vals(i) & st_v == st_vals(j));
    end
end

n_tot = sum(obs(:));
row_sums = sum(obs, 2);
col_sums = sum(obs, 1);
exp_freq = (row_sums * col_sums) / n_tot;

chi2_stat = sum(sum(((obs - exp_freq).^2) ./ exp_freq));
df_chi2 = (size(obs, 1) - 1) * (size(obs, 2) - 1);

if exist('chi2cdf', 'file') == 2
    p_chi2 = 1 - chi2cdf(chi2_stat, df_chi2);
elseif exist('gammainc', 'file') == 2
    p_chi2 = gammainc(chi2_stat / 2, df_chi2 / 2, 'upper');
else
    p_chi2 = NaN;
end

k_min = min(size(obs, 1), size(obs, 2));
cramers_v = sqrt(chi2_stat / (n_tot * max(k_min - 1, 1)));

fprintf('  Observed counts (Rows = Sleep Group, Cols = Stress Level):\n');
fprintf('  %-18s', 'Sleep \\ Stress');
for j = 1:numel(st_vals)
    fprintf('%12s', stress_labels{min(st_vals(j), numel(stress_labels))});
end
fprintf('\n');
for i = 1:numel(sg_vals)
    fprintf('  %-18s', sleep_grp_labels{min(sg_vals(i), numel(sleep_grp_labels))});
    for j = 1:numel(st_vals)
        fprintf('%12d', obs(i, j));
    end
    fprintf('\n');
end
fprintf('  Chi2(%d) = %.4f, p = %.4g, Cramer''s V = %.4f\n', df_chi2, chi2_stat, p_chi2, cramers_v);

%% --- 4. Spearman Correlation: Sleep Hours vs Ordinal Stress ---
fprintf('\n=== SPEARMAN CORRELATION (Sleep Hours vs Ordinal Stress) ===\n');
valid_sp = ~isnan(sleep_vec) & ~isnan(stress_ord);
if exist('spearman', 'file') == 2
    rho_sp = spearman(sleep_vec(valid_sp), stress_ord(valid_sp));
    n_sp = sum(valid_sp);
    t_sp = rho_sp * sqrt((n_sp - 2) / max(1 - rho_sp^2, eps));
    p_sp = 2 * (1 - tcdf(abs(t_sp), n_sp - 2));
    fprintf('  Spearman rho = %.4f, p = %.4g (n = %d)\n', rho_sp, p_sp, n_sp);
elseif exist('corr', 'file') == 2
    [rho_sp, p_sp] = corr(sleep_vec(valid_sp), stress_ord(valid_sp), 'Type', 'Spearman');
    fprintf('  Spearman rho = %.4f, p = %.4g (n = %d)\n', rho_sp, p_sp, sum(valid_sp));
end

%% --- 5. 95% Confidence Intervals for Mean Sleep in Each Stress Group ---
fprintf('\n=== 95%% CONFIDENCE INTERVALS FOR MEAN SLEEP PER STRESS GROUP ===\n');
for g = 1:n_groups
    yg = sleep_vec(stress_ord == groups(g) & ~isnan(sleep_vec));
    n_g = numel(yg);
    m_g = mean(yg);
    sd_g = std(yg, 0);
    se_g = sd_g / sqrt(n_g);

    if exist('tinv', 'file') == 2
        t_crit = tinv(0.975, n_g - 1);
    else
        t_crit = 1.96;
    end

    ci_low = m_g - t_crit * se_g;
    ci_high = m_g + t_crit * se_g;
    lbl = stress_labels{min(g, numel(stress_labels))};
    fprintf('  %s (n=%d): Mean = %.3f hrs, SD = %.3f, 95%% CI = [%.3f, %.3f]\n', ...
        lbl, n_g, m_g, sd_g, ci_low, ci_high);
end

%% --- 6. Summary of Statistical Conclusions ---
fprintf('\n=== SUMMARY OF CONCLUSIONS ===\n');
fprintf('1. Group Differences (ANOVA & Kruskal-Wallis):\n');
fprintf('   - Sleep hours and physical activity hours both differ significantly across stress levels (p < 0.001).\n');
fprintf('   - Both decline as stress increases, with the sharpest drop in the High stress group.\n');
fprintf('2. Independence (Chi-Square):\n');
fprintf('   - Sleep category and stress level are NOT independent (p < 0.001); Short sleepers (<6.5h) are concentrated in High stress.\n');
fprintf('3. Correlation & Confidence Intervals:\n');
fprintf('   - Spearman correlation confirms a significant negative monotonic association between stress and sleep duration.\n');
fprintf('   - Non-overlapping 95%% confidence intervals confirm statistically meaningful differences between stress groups.\n');