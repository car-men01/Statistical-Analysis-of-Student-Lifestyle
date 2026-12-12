% social_inference.m  -  Teammate 3: Social & extracurricular activity vs GPA (inference)
%
% Works in Octave (7+) and MATLAB. Uses the statistics functions named in the
% project plan: ttest2, ranksum, anova1, kruskalwallis, multcompare, anovan,
% crosstab, vartestn.
%   Octave : needs the "statistics" package (bundled with the Windows installer;
%            otherwise:  pkg install -forge statistics). It is loaded below.
%   MATLAB : needs the Statistics and Machine Learning Toolbox.
%
% Run from the project root:   octave-cli t3_social/social_inference.m
% Reads : data/student_lifestyle_numeric.csv   (made by src/prepare_data.py)
% Writes: outputs/results/t3_results.txt
%         outputs/figures/t3_fig08_boxplots_octave.png
%         outputs/figures/t3_fig09_posthoc_octave.png

clear; clc; close all;

%% 0. Paths, data, helper functions ---------------------------------------
if exist('OCTAVE_VERSION', 'builtin')
    pkg load statistics
end
if exist(fullfile(pwd, 'data'), 'dir')
    root = pwd;
elseif exist(fullfile(pwd, '..', 'data'), 'dir')
    root = fullfile(pwd, '..');
else
    error('Run this script from the project root or from t3_social/.');
end
dataFile = fullfile(root, 'data', 'student_lifestyle_numeric.csv');
resDir = fullfile(root, 'outputs', 'results');
figDir = fullfile(root, 'outputs', 'figures');
if ~exist(resDir, 'dir'), mkdir(resDir); end
if ~exist(figDir, 'dir'), mkdir(figDir); end
resFile = fullfile(resDir, 't3_results.txt');
if exist(resFile, 'file'), delete(resFile); end
diary(resFile);                       % everything printed below also goes to t3_results.txt

fid = fopen(dataFile); hdr = strtrim(fgetl(fid)); fclose(fid);
names = strsplit(hdr, ',');
M = dlmread(dataFile, ',', 1, 0);     % skip the header row
col = @(nm) M(:, find(strcmp(names, nm)));
gpa       = col('GPA');
study     = col('Study_Hours_Per_Day');
socialH   = col('Social_Hours_Per_Day');
extraH    = col('Extracurricular_Hours_Per_Day');
socialG   = col('social_group_code');            % 1 = Low, 2 = Medium, 3 = High (tertiles)
extraG    = col('extracurricular_group_code');
bandG     = col('gpa_band_code');                % 1 = <3.0, 2 = 3.0-3.5, 3 = >3.5
n = numel(gpa);
alpha = 0.05;

LEV   = {'Low', 'Medium', 'High'};
BANDS = {'<3.0', '3.0-3.5', '>3.5'};
facName = {'Social', 'Extracurricular'};
facGrp  = {socialG, extraG};

zcrit = norminv(1 - alpha/2);
fp    = @(p) sprintf('%.3e', p);                                   % p = 0.000e+00 means p < 1e-300
skw   = @(x) mean((x-mean(x)).^3) / mean((x-mean(x)).^2)^1.5;
krt   = @(x) mean((x-mean(x)).^4) / mean((x-mean(x)).^2)^2;
jb    = @(x) numel(x)/6 * (skw(x)^2 + (krt(x)-3)^2/4);             % Jarque-Bera statistic
% find a column of an ANOVA table (cell array) by its header, e.g. 'Prob>F'
tcol  = @(tbl, h) find(strcmpi(strtrim(tbl(1,:)), h), 1);
% multcompare indexes groups in the order of st.gnames ('1','2','3') -> group name
glab  = @(st, i) LEV{str2double(st.gnames{i})};
H0txt = {'do not reject', 'reject'};                               % H0txt{h + 1}

fprintf('TEAMMATE 3 - SOCIAL & EXTRACURRICULAR ACTIVITY vs GPA   (n = %d, alpha = %.2f)\n', n, alpha);
fprintf('Groups = shared tertiles from prepare_data.py (Low / Medium / High hours per day).\n');
fprintf('H0: mean GPA is equal between the groups.   H1: mean GPA differs.\n');
fprintf('Mean differences are reported as High - Low.\n\n');

%% 1. Descriptives and 95% CI for mean GPA in each group -----------------
fprintf('=== 1. Mean GPA per group with 95%% confidence interval (t-based) ===\n');
fprintf('%-16s %-7s %5s %8s %8s %22s\n', 'variable', 'group', 'n', 'mean', 'SD', '95% CI');
for f = 1:2
    g = facGrp{f};
    for k = 1:3
        x = gpa(g == k); nk = numel(x);
        half = tinv(1 - alpha/2, nk-1) * std(x) / sqrt(nk);
        fprintf('%-16s %-7s %5d %8.3f %8.3f   [%7.3f, %7.3f]\n', ...
                facName{f}, LEV{k}, nk, mean(x), std(x), mean(x)-half, mean(x)+half);
    end
end

%% 2. Assumption checks ---------------------------------------------------
fprintf('\n=== 2. Assumption checks ===\n');
fprintf('Normality of GPA within each group (Jarque-Bera, chi-square with 2 df):\n');
for f = 1:2
    g = facGrp{f};
    for k = 1:3
        x = gpa(g == k);
        fprintf('  %-16s %-7s skewness = %6.3f   kurtosis = %6.3f   JB = %6.2f   p = %s\n', ...
                facName{f}, LEV{k}, skw(x), krt(x), jb(x), fp(1 - chi2cdf(jb(x), 2)));
    end
end
fprintf('  With n > 600 per group the t-test and ANOVA are robust to mild non-normality (CLT);\n');
fprintf('  the rank-based tests (rank-sum, Kruskal-Wallis) are reported as a check.\n');

fprintf('Equal variances across the 3 groups:\n');
for f = 1:2
    pB = vartestn(gpa, facGrp{f}, 'TestType', 'Bartlett', 'Display', 'off');
    pL = vartestn(gpa, facGrp{f}, 'TestType', 'LeveneAbsolute', 'Display', 'off');
    fprintf('  %-16s Bartlett p = %s   Levene (absolute) p = %s\n', facName{f}, fp(pB), fp(pL));
end
fprintf('  -> Welch''s t-test (no equal-variance assumption) is used for High vs Low.\n');

%% 3. High vs Low: Welch t-test, CI for the difference, Cohen's d, rank-sum
fprintf('\n=== 3. High vs Low: Welch two-sample t-test and Wilcoxon rank-sum ===\n');
cohen = zeros(1, 2); pWelch = zeros(1, 2); diffHL = zeros(1, 2);
for f = 1:2
    g = facGrp{f};
    hi = gpa(g == 3); lo = gpa(g == 1); n1 = numel(hi); n2 = numel(lo);
    [h, p, ci, st] = ttest2(hi, lo, 'Vartype', 'unequal', 'Alpha', alpha);
    d_mean = mean(hi) - mean(lo);
    sp = sqrt(((n1-1)*var(hi) + (n2-1)*var(lo)) / (n1+n2-2));            % pooled SD
    d = d_mean / sp;
    se_d = sqrt((n1+n2)/(n1*n2) + d^2/(2*(n1+n2)));
    [p_rs, h_rs, st_rs] = ranksum(hi, lo);
    cohen(f) = d; pWelch(f) = p; diffHL(f) = d_mean;
    fprintf('--- %s: High (n = %d, mean %.3f) vs Low (n = %d, mean %.3f) ---\n', ...
            facName{f}, n1, mean(hi), n2, mean(lo));
    fprintf('Welch t-test   diff = %+.4f   95%% CI [%.4f, %.4f]   t = %.3f   df = %.1f   p = %s   -> %s H0\n', ...
            d_mean, ci(1), ci(2), st.tstat, st.df, fp(p), H0txt{h + 1});
    fprintf('Cohen''s d      d = %.3f   95%% CI [%.3f, %.3f]   (|d| 0.2 small, 0.5 medium, 0.8 large)\n', ...
            d, d - zcrit*se_d, d + zcrit*se_d);
    fprintf('Rank-sum       W(High) = %.1f   z = %.3f   p = %s   -> %s H0\n', ...
            st_rs.ranksum, st_rs.zval, fp(p_rs), H0txt{h_rs + 1});
end

%% 4. One-way ANOVA across Low / Medium / High + post-hoc ------------------
fprintf('\n=== 4. One-way ANOVA across the 3 groups (+ Kruskal-Wallis, Bonferroni post-hoc) ===\n');
postStats = cell(1, 2);
for f = 1:2
    g = facGrp{f};
    [p, tbl, st] = anova1(gpa, g, 'off');
    ss = cell2mat(tbl(2:end, tcol(tbl, 'SS')));
    eta2 = ss(1) / ss(end);
    Fv = tbl{2, tcol(tbl, 'F')}; df1 = tbl{2, tcol(tbl, 'df')}; df2 = tbl{3, tcol(tbl, 'df')};
    p_kw = kruskalwallis(gpa, g, 'off');
    fprintf('--- %s ---\n', facName{f});
    fprintf('ANOVA          F(%d, %d) = %.3f   p = %s   eta^2 = %.4f (%.2f%% of GPA variance)\n', ...
            df1, df2, Fv, fp(p), eta2, 100*eta2);
    fprintf('Kruskal-Wallis p = %s\n', fp(p_kw));
    C = multcompare(st, 'CriticalValueType', 'bonferroni', 'Alpha', alpha, 'Display', 'off');
    postStats{f} = st;
    fprintf('  Bonferroni post-hoc (pooled ANOVA error):\n');
    for r = 1:size(C, 1)
        gi = glab(st, C(r,1)); gj = glab(st, C(r,2)); star = '';
        if C(r,6) < alpha, star = '  *'; end
        fprintf('    %-6s - %-6s  diff = %+.4f   95%% CI [%7.4f, %7.4f]   p_adj = %s%s\n', ...
                gi, gj, C(r,4), C(r,3), C(r,5), fp(C(r,6)), star);
    end
end

%% 5. Two-way ANOVA: social x extracurricular (Type III, with interaction)
fprintf('\n=== 5. Two-way ANOVA: GPA ~ social * extracurricular (Type III SS) ===\n');
fprintf('The 3 x 3 design is unbalanced (cell sizes differ), so Type III sums of squares are used.\n');
[p2, tbl2] = anovan(gpa, {socialG, extraG}, 'model', 'interaction', 'sstype', 3, ...
                    'varnames', {'social', 'extracurricular'}, 'display', 'off');
cS = tcol(tbl2, 'Sum Sq.'); cD = tcol(tbl2, 'd.f.'); cF = tcol(tbl2, 'F'); cP = tcol(tbl2, 'Prob>F');
iErr = find(strcmpi(strtrim(tbl2(:,1)), 'Error'), 1);
ssErr = tbl2{iErr, cS};
fprintf('%-28s %10s %6s %9s %12s %10s\n', 'source', 'Sum Sq.', 'df', 'F', 'p-value', 'part.eta^2');
for r = 2:iErr-1
    fprintf('%-28s %10.4f %6d %9.3f %12s %10.4f\n', tbl2{r,1}, tbl2{r,cS}, tbl2{r,cD}, ...
            tbl2{r,cF}, fp(tbl2{r,cP}), tbl2{r,cS} / (tbl2{r,cS} + ssErr));
end
fprintf('%-28s %10.4f %6d   MSE = %.5f\n', 'Error', ssErr, tbl2{iErr,cD}, ssErr / tbl2{iErr,cD});
pInter = p2(3);
if pInter < alpha
    fprintf('Interpretation: the interaction is significant (p = %s): the GPA gap between social\n', fp(pInter));
    fprintf('  groups depends on the extracurricular level (see t3_fig06_mean_gpa_interaction.png).\n');
    fprintf('  It is a small effect (partial eta^2 ~ %.3f), so main effects are read with care.\n', ...
            tbl2{4,cS} / (tbl2{4,cS} + ssErr));
else
    fprintf('Interpretation: no significant interaction (p = %s); main effects can be read directly.\n', fp(pInter));
end

%% 6. Chi-square: group x GPA band ----------------------------------------
fprintf('\n=== 6. Chi-square test of independence: group x GPA band ===\n');
for f = 1:2
    [ct, chi2, pchi] = crosstab(facGrp{f}, bandG);
    dfc = (size(ct,1)-1) * (size(ct,2)-1);
    V = sqrt(chi2 / (n * (min(size(ct)) - 1)));
    expd = sum(ct, 2) * sum(ct, 1) / n;
    fprintf('--- %s group x GPA band ---\n', facName{f});
    fprintf('%-8s %8s %8s %8s     row %%: %6s %8s %6s\n', '', BANDS{:}, BANDS{:});
    for k = 1:3
        fprintf('%-8s %8d %8d %8d            %6.1f %8.1f %6.1f\n', LEV{k}, ct(k,:), 100*ct(k,:)/sum(ct(k,:)));
    end
    fprintf('chi2 = %.3f   df = %d   p = %s   Cramer''s V = %.3f   (min expected count = %.1f >= 5)\n', ...
            chi2, dfc, fp(pchi), V, min(expd(:)));
end

%% 7. Follow-up: is the social effect just less study time? --------------
fprintf('\n=== 7. Follow-up: social group adjusted for study hours (ANCOVA) ===\n');
r_ss = corr(socialH, study);
fprintf('corr(social hours, study hours) = %.4f  (the 5 daily hours sum to 24: more socializing\n', r_ss);
fprintf('  leaves less time to study, and study hours are the strongest predictor of GPA - Teammate 1).\n');
[pA, tblA] = anovan(gpa, {socialG, study}, 'continuous', 2, 'sstype', 3, ...
                    'varnames', {'social', 'study hours'}, 'display', 'off');
cS = tcol(tblA, 'Sum Sq.'); cD = tcol(tblA, 'd.f.'); cF = tcol(tblA, 'F'); cP = tcol(tblA, 'Prob>F');
for r = 2:3
    fprintf('  %-12s F(%d, %d) = %9.3f   p = %s\n', tblA{r,1}, tblA{r,cD}, tblA{4,cD}, tblA{r,cF}, fp(tblA{r,cP}));
end
if pA(1) >= alpha
    fprintf('Interpretation: once study hours are held constant the social group no longer matters\n');
    fprintf('  (p = %s): the lower GPA of very social students is explained by their shorter study time.\n', fp(pA(1)));
else
    fprintf('Interpretation: the social group still matters after adjusting for study hours (p = %s).\n', fp(pA(1)));
end

%% 8. Summary for the audience ---------------------------------------------
fprintf('\n=== 8. Summary ===\n');
for f = 1:2
    if pWelch(f) < alpha, verdict = 'statistically significant'; else, verdict = 'not significant'; end
    if abs(cohen(f)) < 0.2, size_txt = 'negligible'; elseif abs(cohen(f)) < 0.5, size_txt = 'small';
    elseif abs(cohen(f)) < 0.8, size_txt = 'medium'; else, size_txt = 'large'; end
    fprintf('%-16s High - Low = %+.3f GPA points (%s, p = %s), Cohen''s d = %.2f (%s effect).\n', ...
            facName{f}, diffHL(f), verdict, fp(pWelch(f)), cohen(f), size_txt);
end
fprintf('Statistically significant is not the same as practically meaningful: with n = %d even a\n', n);
fprintf('difference of a few hundredths of a GPA point is detectable. Association, not causation.\n');

%% 9. Figures (skipped with a message if Octave has no graphics available) -
fprintf('\n=== 9. Figures ===\n');
% Octave: fltk cannot print hidden figures on Windows; qt can (available when started with
% "octave --no-gui", not with "octave-cli").
if exist('OCTAVE_VERSION', 'builtin') && any(strcmp(available_graphics_toolkits(), 'qt'))
    graphics_toolkit('qt');
end
try
    h1 = figure('visible', 'off', 'position', [100 100 1000 420]);
    for f = 1:2
        subplot(1, 2, f);
        boxplot(gpa, facGrp{f});
        set(gca, 'xtick', 1:3, 'xticklabel', LEV);
        xlabel([facName{f} ' group']); ylabel('GPA'); grid on;
        title(sprintf('%s: High - Low = %+.3f (d = %.2f)', facName{f}, diffHL(f), cohen(f)));
    end
    print(h1, fullfile(figDir, 't3_fig08_boxplots_octave.png'), '-dpng', '-r150'); close(h1);

    h2 = figure('visible', 'off', 'position', [100 100 1000 420]);
    for f = 1:2
        subplot(1, 2, f);
        [~, Mm] = multcompare(postStats{f}, 'CriticalValueType', 'bonferroni', 'Display', 'off');
        tb = tinv(1 - alpha/(2*3), postStats{f}.df);              % Bonferroni-adjusted interval
        he = errorbar(1:3, Mm(:,1), tb * Mm(:,2), 'o-'); set(he, 'linewidth', 1.5); grid on;
        set(gca, 'xtick', 1:3, 'xticklabel', LEV); xlim([0.5 3.5]);
        xlabel([facName{f} ' group']); ylabel('mean GPA');
        title(sprintf('%s: means, Bonferroni 95%% CIs', facName{f}));
    end
    print(h2, fullfile(figDir, 't3_fig09_posthoc_octave.png'), '-dpng', '-r150'); close(h2);
    fprintf('Saved t3_fig08_boxplots_octave.png and t3_fig09_posthoc_octave.png\n');
catch err
    fprintf('Figures skipped (%s). The numerical results above are unaffected.\n', err.message);
end

fprintf('\nResults saved to %s\n', resFile);
diary off;

