% study_inference.m  -  Teammate 1: Study hours vs GPA (inference)
%
% Works in Octave (6+) and MATLAB. Uses ONLY core functions, so the Octave
% "statistics" package is NOT required (t / F p-values come from betainc).
%
% Run from the project root:   octave-cli teammate1_study/study_inference.m
% Reads : data/student_lifestyle_numeric.csv   (made by src/prepare_data.py)
% Writes: outputs/results/t1_results.txt
%         outputs/figures/t1_fig06_regression_octave.png
%         outputs/figures/t1_fig07_diagnostics_octave.png

clear; clc; close all;

%% 0. Paths, data, helper functions ---------------------------------------
if exist(fullfile(pwd, 'data'), 'dir')
    root = pwd;
elseif exist(fullfile(pwd, '..', 'data'), 'dir')
    root = fullfile(pwd, '..');
else
    error('Run this script from the project root or from teammate1_study/.');
end
dataFile = fullfile(root, 'data', 'student_lifestyle_numeric.csv');
resDir = fullfile(root, 'outputs', 'results');
figDir = fullfile(root, 'outputs', 'figures');
if ~exist(resDir, 'dir'), mkdir(resDir); end
if ~exist(figDir, 'dir'), mkdir(figDir); end
resFile = fullfile(resDir, 't1_results.txt');
if exist(resFile, 'file'), delete(resFile); end
diary(resFile);                       % everything printed below also goes to t1_results.txt

fid = fopen(dataFile); hdr = strtrim(fgetl(fid)); fclose(fid);
names = strsplit(hdr, ',');
M = dlmread(dataFile, ',', 1, 0);     % skip the header row
col = @(nm) M(:, find(strcmp(names, nm)));
study  = col('Study_Hours_Per_Day');
extra  = col('Extracurricular_Hours_Per_Day');
sleep  = col('Sleep_Hours_Per_Day');
social = col('Social_Hours_Per_Day');
phys   = col('Physical_Activity_Hours_Per_Day');
gpa    = col('GPA');
n = numel(gpa);
alpha = 0.05;

% distribution helpers built from core functions
tcrit  = @(df) sqrt(df .* (1 - betaincinv(alpha, df/2, 0.5)) ./ betaincinv(alpha, df/2, 0.5));
p_t    = @(t, df) betainc(df ./ (df + t.^2), df/2, 0.5);          % two-sided p of a t value
p_F    = @(F, d1, d2) betainc(d2 ./ (d2 + d1 .* F), d2/2, d1/2);  % upper-tail p of an F value
zcrit  = sqrt(2) * erfinv(1 - alpha);                             % 1.96 for alpha = 0.05
fp     = @(p) sprintf('%.3e', p);                                 % p = 0.000e+00 means p < 1e-300
pearson = @(a, b) sum((a-mean(a)).*(b-mean(b))) / sqrt(sum((a-mean(a)).^2) * sum((b-mean(b)).^2));
skw    = @(x) mean((x-mean(x)).^3) / mean((x-mean(x)).^2)^1.5;
krt    = @(x) mean((x-mean(x)).^4) / mean((x-mean(x)).^2)^2;
jb     = @(x) numel(x)/6 * (skw(x)^2 + (krt(x)-3)^2/4);           % Jarque-Bera statistic

fprintf('TEAMMATE 1 - STUDY HOURS vs GPA   (n = %d, alpha = %.2f)\n', n, alpha);
fprintf('H0: no linear relationship between study hours and GPA (rho = 0, slope = 0)\n');
fprintf('H1: there is a linear relationship (rho ~= 0)\n\n');

%% 1. Confidence intervals for the means ----------------------------------
fprintf('=== 1. 95%% confidence intervals for the means (t-based) ===\n');
nm = {'Study hours per day', 'GPA'}; vars = {study, gpa};
for k = 1:2
    x = vars{k}; half = tcrit(n-1) * std(x) / sqrt(n);
    fprintf('%-20s mean = %.3f   95%% CI [%.3f, %.3f]   SD = %.3f\n', ...
            nm{k}, mean(x), mean(x)-half, mean(x)+half, std(x));
end

%% 2. Normality of the variables (Jarque-Bera) ----------------------------
fprintf('\n=== 2. Normality check (Jarque-Bera, chi-square with 2 df) ===\n');
for k = 1:2
    x = vars{k};
    fprintf('%-20s skewness = %6.3f   kurtosis = %6.3f   JB = %8.2f   p = %s\n', ...
            nm{k}, skw(x), krt(x), jb(x), fp(exp(-jb(x)/2)));
end
fprintf('Note: with n = %d even tiny departures give p < 0.05. Pearson/regression need\n', n);
fprintf('normal RESIDUALS (checked in section 4), and Spearman is reported as a robust check.\n');

%% 3. Correlation ----------------------------------------------------------
fprintf('\n=== 3. Correlation: study hours vs GPA ===\n');
r = pearson(study, gpa);
t_r = r * sqrt((n-2) / (1-r^2));
z = atanh(r); se_z = 1 / sqrt(n-3);
ci_r = tanh([z - zcrit*se_z, z + zcrit*se_z]);
fprintf('Pearson  r   = %.4f   95%% CI [%.4f, %.4f]   t = %.2f (df = %d)   p = %s\n', ...
        r, ci_r(1), ci_r(2), t_r, n-2, fp(p_t(t_r, n-2)));

[~, ~, j1] = unique(study); j1 = j1(:); c1 = accumarray(j1, 1); a1 = cumsum(c1) - (c1-1)/2; rs = a1(j1);
[~, ~, j2] = unique(gpa);   j2 = j2(:); c2 = accumarray(j2, 1); a2 = cumsum(c2) - (c2-1)/2; rg = a2(j2);
rho = pearson(rs, rg);                                    % Spearman = Pearson on ranks (ties averaged)
t_rho = rho * sqrt((n-2) / (1-rho^2));
se_rho = sqrt((1 + rho^2/2) / (n-3));                     % Bonett-Wright standard error
ci_rho = tanh([atanh(rho) - zcrit*se_rho, atanh(rho) + zcrit*se_rho]);
fprintf('Spearman rho = %.4f   95%% CI [%.4f, %.4f] (approx.)   p = %s\n', ...
        rho, ci_rho(1), ci_rho(2), fp(p_t(t_rho, n-2)));
if abs(r) < 0.1, strength = 'negligible'; elseif abs(r) < 0.3, strength = 'small';
elseif abs(r) < 0.5, strength = 'medium'; else strength = 'large'; end
if r >= 0, direction = 'positive'; else, direction = 'negative'; end
fprintf('Interpretation: a %s %s linear association (Cohen: 0.1 small, 0.3 medium, 0.5 large).\n', ...
        strength, direction);

%% 4. Simple linear regression: GPA = b0 + b1 * StudyHours ----------------
fprintf('\n=== 4. Simple linear regression: GPA ~ study hours ===\n');
X = [ones(n,1), study];
b = X \ gpa;  fit = X * b;  res = gpa - fit;
SSE = sum(res.^2); SST = sum((gpa - mean(gpa)).^2); SSR = SST - SSE;
df = n - 2; s2 = SSE / df;
se = sqrt(diag(s2 * inv(X' * X)));
tv = b ./ se; pv = p_t(tv, df); tc = tcrit(df);
ci_b = [b - tc*se, b + tc*se];
R2 = 1 - SSE/SST; R2adj = 1 - (1-R2)*(n-1)/df;
F = SSR / s2; pF = p_F(F, 1, df);
fprintf('%-12s %10s %10s %10s %24s %12s\n', 'term', 'estimate', 'std.err', 't', '95% CI', 'p-value');
lab = {'intercept', 'study hours'};
for k = 1:2
    fprintf('%-12s %10.4f %10.4f %10.2f   [%9.4f, %9.4f] %12s\n', ...
            lab{k}, b(k), se(k), tv(k), ci_b(k,1), ci_b(k,2), fp(pv(k)));
end
fprintf('R^2 = %.4f   adjusted R^2 = %.4f   RMSE = %.4f GPA points\n', R2, R2adj, sqrt(s2));
fprintf('F(1, %d) = %.2f   p = %s   (R^2 should equal r^2 = %.4f)\n', df, F, fp(pF), r^2);
fprintf('Interpretation: each extra study hour per day is associated with a GPA change of %.3f points\n', b(2));
fprintf('  (95%% CI [%.3f, %.3f]); +1 SD of study time (%.2f h) ~ %+.3f GPA points.\n', ...
        ci_b(2,1), ci_b(2,2), std(study), b(2)*std(study));
fprintf('  Study hours explain %.1f%% of the variation in GPA. Association, not causation.\n', 100*R2);

fprintf('\nPredicted mean GPA with 95%% CI for the mean response:\n');
XtXi = inv(X' * X);
for h = [5 6 7 8 9 10]
    x0 = [1 h]; yh = x0 * b; hw = tc * sqrt(s2 * (x0 * XtXi * x0'));
    fprintf('  %2d h/day -> %.3f   [%.3f, %.3f]\n', h, yh, yh-hw, yh+hw);
end

fprintf('\nResidual diagnostics:\n');
fprintf('  mean residual = %.2e, skewness = %.3f, kurtosis = %.3f, Jarque-Bera p = %s\n', ...
        mean(res), skw(res), krt(res), fp(exp(-jb(res)/2)));
fprintf('  correlation |residual| vs fitted = %.3f  (near 0 -> roughly constant variance)\n', ...
        pearson(abs(res), fit));
fprintf('  (see t1_fig07_diagnostics_octave.png: residual plot and normal Q-Q plot)\n');

%% 5. Optional: multiple regression (sleep is the reference) --------------
fprintf('\n=== 5. Optional: multiple regression GPA ~ study + extracurricular + social + physical ===\n');
Xall = [ones(n,1), study, extra, sleep, social, phys];
fprintf('The 5 hour variables sum to 24, so with all five in the model the design matrix has\n');
fprintf('rank %d but %d columns (perfect collinearity). Sleep is dropped and acts as the\n', rank(Xall), size(Xall,2));
fprintf('reference: a coefficient = GPA change per extra hour taken FROM sleep.\n');
X2 = [ones(n,1), study, extra, social, phys];
b2 = X2 \ gpa; res2 = gpa - X2*b2; k2 = size(X2,2); df2 = n - k2;
s22 = sum(res2.^2) / df2; se2 = sqrt(diag(s22 * inv(X2' * X2)));
tv2 = b2 ./ se2; pv2 = p_t(tv2, df2); tc2 = tcrit(df2);
R22 = 1 - sum(res2.^2)/SST;
lab2 = {'intercept', 'study', 'extracurr.', 'social', 'physical'};
fprintf('%-12s %10s %10s %24s %12s\n', 'term', 'estimate', 'std.err', '95% CI', 'p-value');
for k = 1:k2
    fprintf('%-12s %10.4f %10.4f   [%9.4f, %9.4f] %12s\n', lab2{k}, b2(k), se2(k), ...
            b2(k)-tc2*se2(k), b2(k)+tc2*se2(k), fp(pv2(k)));
end
fprintf('R^2 = %.4f (simple model: %.4f)\n', R22, R2);

%% 6. Figures (skipped with a message if Octave has no graphics available) -
fprintf('\n=== 6. Figures ===\n');
try
    h1 = figure('visible', 'off');
    plot(study, gpa, '.', 'MarkerSize', 6); hold on;
    xs = linspace(min(study), max(study), 100)';
    plot(xs, b(1) + b(2)*xs, 'r-', 'LineWidth', 2);
    xlabel('Study hours per day'); ylabel('GPA'); grid on;
    title(sprintf('GPA = %.3f + %.3f * hours   (r = %.2f, R^2 = %.2f)', b(1), b(2), r, R2));
    print(h1, fullfile(figDir, 't1_fig06_regression_octave.png'), '-dpng', '-r150'); close(h1);

    h2 = figure('visible', 'off');
    subplot(1, 2, 1);
    plot(fit, res, '.', 'MarkerSize', 5); hold on; plot([min(fit) max(fit)], [0 0], 'r-');
    xlabel('Fitted GPA'); ylabel('Residual'); title('Residuals vs fitted'); grid on;
    subplot(1, 2, 2);
    q = sqrt(2) * erfinv(2 * (((1:n)' - 0.5) / n) - 1);          % normal quantiles
    plot(q, sort(res), '.', 'MarkerSize', 5); hold on;
    plot([min(q) max(q)], std(res) * [min(q) max(q)], 'r-');
    xlabel('Theoretical quantiles'); ylabel('Residual quantiles'); title('Normal Q-Q plot'); grid on;
    print(h2, fullfile(figDir, 't1_fig07_diagnostics_octave.png'), '-dpng', '-r150'); close(h2);
    fprintf('Saved t1_fig06_regression_octave.png and t1_fig07_diagnostics_octave.png\n');
catch err
    fprintf('Figures skipped (%s). The numerical results above are unaffected.\n', err.message);
end

fprintf('\nResults saved to %s\n', resFile);
diary off;