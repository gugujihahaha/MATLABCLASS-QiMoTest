%% generate_all_figures.m
% 生成论文所需全部图表，保存至 Result/ 文件夹
% 需先运行 preprocess_data.m 及各 solve 脚本

clear; clc;
scriptDir = fileparts(mfilename('fullpath'));
if isempty(scriptDir), scriptDir = pwd; end
rootDir = fileparts(scriptDir); cd(rootDir);

yalmipDir = fullfile(scriptDir, 'YALMIP-master');
if exist(yalmipDir, 'dir'), addpath(genpath(yalmipDir)); end
addpath(scriptDir);

fprintf('===== 生成论文图表 =====\n');

%% 加载所有数据
load(fullfile(rootDir, 'Data', 'preprocessed_data.mat'));
load(fullfile(rootDir, 'Result', 'result1_1.mat'));
p1s1_profit = annualProfit; p1s1_crop = cropMatrix;
load(fullfile(rootDir, 'Result', 'result1_2.mat'));
p1s2_profit = annualProfit; p1s2_crop = cropMatrix;
load(fullfile(rootDir, 'Result', 'result2.mat'));
p2_profit = annualProfit; p2_crop = cropMatrix;
if exist(fullfile(rootDir, 'Result', 'comparison_data.mat'), 'file')
    load(fullfile(rootDir, 'Result', 'comparison_data.mat'));
end

yearLabels = 2024:2030;
T = 7;
plotIDs = plotInfo.IDs;
cropNamesShort = cell(nCrops, 1);
for j = 1:nCrops
    nm = cropInfo.names{j};
    if ischar(nm), cropNamesShort{j} = strtrim(nm); else cropNamesShort{j} = ''; end
end

outDir = fullfile(rootDir, 'Result');
if ~exist(outDir, 'dir'), mkdir(outDir); end

%% 图1: 问题1两情景各年利润对比（论文风格）
fprintf('[1/12] 图1: 问题1利润对比...\n');
figure('Position',[100 100 900 500],'Color','w');
b = bar(yearLabels, [p1s1_profit(:)/1e4, p1s2_profit(:)/1e4], 0.8);
b(1).FaceColor = [0.25 0.55 0.85]; b(2).FaceColor = [0.85 0.33 0.25];
set(gca,'FontSize',11,'FontName','SimHei');
xlabel('年份','FontSize',12); ylabel('年利润（万元）','FontSize',12);
legend('情景(1) \alpha=0 (滞销浪费)', '情景(2) \alpha=0.5 (半价出售)', ...
    'Location','northwest','FontSize',10);
title('图1: 问题1两种情景下2024—2030年利润对比','FontSize',13,'FontWeight','bold');
grid on; box on;
text(2024, max(p1s2_profit)/1e4*0.95, ...
    sprintf('情景(1)总利润: %.0f万元\n情景(2)总利润: %.0f万元\n提升: +%.0f%%', ...
    sum(p1s1_profit)/1e4, sum(p1s2_profit)/1e4, ...
    (sum(p1s2_profit)-sum(p1s1_profit))/sum(p1s1_profit)*100), ...
    'FontSize',9,'BackgroundColor',[1 1 0.9],'EdgeColor',[0.5 0.5 0.5]);
saveas(gcf, fullfile(outDir, 'fig1_profit_comparison.png'));
close;

%% 图2: 2026年种植结构空间分布热力图
fprintf('[2/12] 图2: 种植结构热力图...\n');
cm26 = p1s2_crop{3};  % 2026, scenario 2
% 选取有种植的地块和作物
activePlots = find(sum(cm26,2) > 0.01);
activeCrops = find(sum(cm26,1) > 0.01);
dataHeat = cm26(activePlots, activeCrops);
figure('Position',[100 100 1200 600],'Color','w');
imagesc(dataHeat); colormap(flipud(hot));
caxis([0 max(dataHeat(:))*0.8]); colorbar;
set(gca,'FontSize',8,'FontName','SimHei',...
    'XTick',1:length(activeCrops),'XTickLabel',cropNamesShort(activeCrops),...
    'YTick',1:length(activePlots),'YTickLabel',plotIDs(activePlots));
xtickangle(45);
title('图2: 2026年地块—作物种植面积热力图（问题1情景2）','FontSize',13,'FontWeight','bold');
xlabel('作物','FontSize',11); ylabel('地块','FontSize',11);
saveas(gcf, fullfile(outDir, 'fig2_heatmap.png'));
close;

%% 图3: 各类型地块作物面积堆叠图 (2026, 情景2)
fprintf('[3/12] 图3: 作物面积堆叠图...\n');
figure('Position',[100 100 1000 550],'Color','w');
typeNames = {'平旱地','梯田','山坡地','水浇地','普通大棚','智慧大棚'};
typeIndices = {plotClasses.A, plotClasses.B, plotClasses.C, ...
    plotClasses.D, plotClasses.E, plotClasses.F};
for pt = 1:6
    subplot(2,3,pt);
    idx = typeIndices{pt};
    totalByCrop = sum(cm26(idx,:), 1);
    [sortedArea, sortOrder] = sort(totalByCrop, 'descend');
    topN = min(5, sum(sortedArea > 0.001));
    if topN == 0, title(typeNames{pt}); continue; end
    topCrops = sortOrder(1:topN);
    otherArea = sum(totalByCrop) - sum(sortedArea(1:topN));
    pieData = [sortedArea(1:topN)'; otherArea];
    pieLabels = cell(topN+1,1);
    for kk = 1:topN
        pieLabels{kk} = cropNamesShort{topCrops(kk)};
    end
    pieLabels{end} = '其他';
    if otherArea < 1e-6, pieData = pieData(1:topN); pieLabels = pieLabels(1:topN); end
    h = pie(pieData, pieLabels);
    title(sprintf('%s (%.0f亩)', typeNames{pt}, sum(area(idx))), 'FontSize',10,'FontWeight','bold');
end
sgtitle('图3: 2026年各类型地块作物种植面积占比','FontSize',13,'FontWeight','bold');
saveas(gcf, fullfile(outDir, 'fig3_pie_by_type.png'));
close;

%% 图4: 问题2 逐年收入/成本/利润趋势
fprintf('[4/12] 图4: 问题2趋势图...\n');
rev_est = zeros(T,1); cost_est = zeros(T,1);
for t = 1:T
    cm_t = p2_crop{t};
    for i = 1:nPlots
        for j = 1:nCrops
            if cm_t(i,j) > 0
                cost_est(t) = cost_est(t) + cm_t(i,j) * cost(i,j,1) * (1+0.05)^(t-1);
                if any(allowed(i,j,:))
                    rev_est(t) = rev_est(t) + cm_t(i,j) * yield(i,j,1) * price(j);
                end
            end
        end
    end
end
rev_est = p2_profit + cost_est;  % profit = rev - cost => rev = profit + cost

figure('Position',[100 100 900 500],'Color','w');
yyaxis left;
plot(yearLabels, rev_est/1e4, 'b-o', 'LineWidth',1.8, 'MarkerSize',8); hold on;
plot(yearLabels, cost_est/1e4, 'r-s', 'LineWidth',1.8, 'MarkerSize',8);
ylabel('金额（万元）','FontSize',12);
yyaxis right;
plot(yearLabels, p2_profit/1e4, 'g-^', 'LineWidth',2, 'MarkerSize',8, 'MarkerFaceColor','g');
ylabel('利润（万元）','FontSize',12);
set(gca,'FontSize',11,'FontName','SimHei');
legend('总收入','总成本','净利润','Location','northwest','FontSize',10);
xlabel('年份','FontSize',12);
title('图4: 问题2 2024—2030年收入、成本与利润变化趋势','FontSize',13,'FontWeight','bold');
grid on; box on;
% 标注增长率
text(2029, rev_est(end)/1e4, sprintf('收入CAGR: %.1f%%', ...
    ((rev_est(end)/rev_est(1))^(1/6)-1)*100), 'FontSize',9,'Color','b');
text(2029, cost_est(end)/1e4*0.8, sprintf('成本CAGR: %.1f%%', ...
    ((cost_est(end)/cost_est(1))^(1/6)-1)*100), 'FontSize',9,'Color','r');
saveas(gcf, fullfile(outDir, 'fig4_p2_trend.png'));
close;

%% 图5: 问题3 随机模拟利润分布直方图
fprintf('[5/12] 图5: 利润分布直方图...\n');
if exist('profit_sim','var') && sum(~isnan(profit_sim)) > 0
    profit_valid = profit_sim(~isnan(profit_sim));
    figure('Position',[100 100 900 500],'Color','w');
    histogram(profit_valid/1e4, 10, 'FaceColor',[0.3 0.6 0.9], ...
        'EdgeColor','k','LineWidth',0.8); hold on;
    xline(profit_det/1e4, 'r--', 'LineWidth',2.5);
    xline(mean(profit_valid)/1e4, 'b-', 'LineWidth',2.5);
    set(gca,'FontSize',11,'FontName','SimHei');
    xlabel('总利润（万元）','FontSize',12);
    ylabel('频数','FontSize',12);
    title(sprintf('图5: 随机模拟利润分布 (S=%d)', length(profit_valid)), ...
        'FontSize',13,'FontWeight','bold');
    legend({'情景频数', sprintf('问题2利润=%.0f万', profit_det/1e4), ...
        sprintf('随机均值=%.0f万', mean(profit_valid)/1e4)}, ...
        'Location','northwest','FontSize',10);
    grid on; box on;
    text(mean(profit_valid)/1e4*0.98, max(histcounts(profit_valid/1e4,10))*0.85, ...
        sprintf('均值=%.0f万 ± %.0f万\nCV=%.1f%%', ...
        mean(profit_valid)/1e4, std(profit_valid)/1e4, ...
        std(profit_valid)/mean(profit_valid)*100), ...
        'FontSize',9,'BackgroundColor',[1 1 0.9],'EdgeColor',[0.5 0.5 0.5]);
    saveas(gcf, fullfile(outDir, 'fig5_profit_histogram.png'));
    close;
end

%% 图6: 灵敏度分析 — 最小面积参数变化
fprintf('[6/12] 图6: 最小面积灵敏度分析...\n');
minAreaVals = [0.05, 0.1, 0.2, 0.5, 1.0];
sensProfit = zeros(size(minAreaVals));
extra = struct('bean_all',cropClasses.bean_all,'rice_id',cropClasses.rice,...
    'veg_first',cropClasses.veg_first,'veg_second_D',cropClasses.veg_second_D,...
    'mushroom_ids',cropClasses.mushroom,...
    'veg_all',[cropClasses.veg_first,cropClasses.veg_second_D]);

y_by_year = cell(1,T); c_by_year = cell(1,T); p_by_year = cell(1,T);
for t=1:T, y_by_year{t}=yield; c_by_year{t}=cost; p_by_year{t}=price; end

for k = 1:length(minAreaVals)
    ma = minAreaVals(k);
    fprintf('  最小面积=%.2f 亩...', ma);
    try
        [~, prof] = model_builder(allowed, area, plotInfo.typeCodes, ...
            y_by_year, c_by_year, p_by_year, Q, bean_history, ma, 0.5, extra);
        sensProfit(k) = prof;
        fprintf(' 利润=%.0f\n', prof);
    catch
        sensProfit(k) = NaN;
        fprintf(' 失败\n');
    end
    yalmip('clear');
end

figure('Position',[100 100 800 450],'Color','w');
plot(minAreaVals, sensProfit/1e4, 'b-o', 'LineWidth',1.8, 'MarkerSize',10, ...
    'MarkerFaceColor','b'); hold on;
plot(minAreaVals(2), sensProfit(2)/1e4, 'r*', 'MarkerSize',15, 'LineWidth',2);
set(gca,'FontSize',11,'FontName','SimHei');
xlabel('最小种植面积（亩）','FontSize',12);
ylabel('总利润（万元）','FontSize',12);
title('图6: 最小种植面积参数灵敏度分析','FontSize',13,'FontWeight','bold');
legend('不同最小面积下的利润', '基准值 (0.1亩)', 'Location','best','FontSize',10);
grid on; box on;
saveas(gcf, fullfile(outDir, 'fig6_sensitivity_minarea.png'));
close;
fprintf('  灵敏度结果: %s 万元\n', mat2str(round(sensProfit/1e4, 0)));

%% 图7: 灵敏度分析 — 成本增长率变化
fprintf('[7/12] 图7: 成本增长率灵敏度分析...\n');
costGrowthVals = [0.02, 0.035, 0.05, 0.065, 0.08];
sensProfit2 = zeros(size(costGrowthVals));

for k = 1:length(costGrowthVals)
    cg = costGrowthVals(k);
    fprintf('  成本增长率=%.1f%%...', cg*100);
    c_by = cell(1,T);
    for t=1:T, c_by{t}=cost*(1+cg)^(t-1); end
    try
        [~, prof] = model_builder(allowed, area, plotInfo.typeCodes, ...
            y_by_year, c_by, p_by_year, Q, bean_history, 0.1, 0.5, extra);
        sensProfit2(k) = prof;
        fprintf(' 利润=%.0f\n', prof);
    catch
        sensProfit2(k) = NaN;
        fprintf(' 失败\n');
    end
    yalmip('clear');
end

figure('Position',[100 100 800 450],'Color','w');
plot(costGrowthVals*100, sensProfit2/1e4, 'r-s', 'LineWidth',1.8, ...
    'MarkerSize',10, 'MarkerFaceColor','r'); hold on;
plot(5, sensProfit2(3)/1e4, 'b*', 'MarkerSize',15,'LineWidth',2);
set(gca,'FontSize',11,'FontName','SimHei');
xlabel('成本年增长率（%）','FontSize',12);
ylabel('总利润（万元）','FontSize',12);
title('图7: 种植成本增长率灵敏度分析','FontSize',13,'FontWeight','bold');
legend('不同成本增长率下的利润', '基准值 (5%)', 'Location','best','FontSize',10);
grid on; box on;
saveas(gcf, fullfile(outDir, 'fig7_sensitivity_cost.png'));
close;

%% 图8: 2024—2030年各类型地块豆类种植统计
fprintf('[8/12] 图8: 轮作豆类统计...\n');
beanYears = zeros(6, T);  % 6 types × 7 years
for t = 1:T
    cm = p1s2_crop{t};
    for pt = 1:6
        idx = find(plotInfo.typeCodes == pt);
        totalBean = 0;
        for i_idx = 1:length(idx)
            i = idx(i_idx);
            beanCropArea = sum(cm(i, [1:5, 17:19]));
            if beanCropArea > 0.01, totalBean = totalBean + 1; end
        end
        beanYears(pt, t) = totalBean;
    end
end

figure('Position',[100 100 900 500],'Color','w');
colors = lines(6);
for pt = 1:6
    plot(yearLabels, beanYears(pt,:), 'o-', 'Color', colors(pt,:), ...
        'LineWidth',1.5, 'MarkerSize',8, 'MarkerFaceColor', colors(pt,:)); hold on;
end
set(gca,'FontSize',11,'FontName','SimHei');
xlabel('年份','FontSize',12); ylabel('种植豆类地块数','FontSize',12);
title('图8: 2024—2030年各类型地块种植豆类的地块数量','FontSize',13,'FontWeight','bold');
legend(typeNames, 'Location','eastoutside','FontSize',9);
grid on; box on;
saveas(gcf, fullfile(outDir, 'fig8_bean_rotation.png'));
close;

%% 图9: 问题1情景2 vs 问题2 总种植面积对比
fprintf('[9/12] 图9: 种植面积时变对比...\n');
totalArea_p1 = zeros(T,1); totalArea_p2 = zeros(T,1);
for t = 1:T
    totalArea_p1(t) = sum(p1s2_crop{t}(:));
    totalArea_p2(t) = sum(p2_crop{t}(:));
end

figure('Position',[100 100 800 450],'Color','w');
plot(yearLabels, totalArea_p1, 'b-o', 'LineWidth',1.5,'MarkerSize',8); hold on;
plot(yearLabels, totalArea_p2, 'r-s', 'LineWidth',1.5,'MarkerSize',8);
yline(sum(area)+sum(area(plotInfo.typeCodes>=4)), 'k--','LineWidth',1);
set(gca,'FontSize',11,'FontName','SimHei');
xlabel('年份','FontSize',12); ylabel('总种植面积（亩）','FontSize',12);
title('图9: 问题1与问题2总种植面积对比','FontSize',13,'FontWeight','bold');
legend('问题1（恒定参数）','问题2（时变参数）','理论最大面积','Location','best','FontSize',10);
grid on; box on;
saveas(gcf, fullfile(outDir, 'fig9_area_comparison.png'));
close;

%% 图10: 问题2各作物大类利润贡献堆叠面积图
fprintf('[10/12] 图10: 作物大类利润贡献...\n');
categoryNames = {'粮食豆类(1-5)','粮食谷物(6-16)','蔬菜豆类(17-19)',...
    '蔬菜其他(20-34)','水浇二季(35-37)','食用菌(38-41)'};
catRanges = {1:5, 6:16, 17:19, 20:34, 35:37, 38:41};
catProfit = zeros(length(categoryNames), T);
for c = 1:length(categoryNames)
    for t = 1:T
        cm = p2_crop{t};
        for j = catRanges{c}
            for i = 1:nPlots
                if cm(i,j) > 0
                    yld = yield(i,j,1)*(1+0.075*(j==6||j==7))^(t-1);
                    prc = price(j);
                    if j>=17&&j<=37, prc=prc*(1+0.05)^(t-1); end
                    if j==41, prc=prc*(1-0.05)^(t-1);
                    elseif j>=38&&j<=40, prc=prc*(1-0.03)^(t-1); end
                    cst = cost(i,j,1)*(1+0.05)^(t-1);
                    catProfit(c,t) = catProfit(c,t) + cm(i,j)*(yld*prc-cst);
                end
            end
        end
    end
end

figure('Position',[100 100 900 500],'Color','w');
area(yearLabels, catProfit'/1e4, 'LineWidth',0.5);
set(gca,'FontSize',11,'FontName','SimHei');
xlabel('年份','FontSize',12); ylabel('利润贡献（万元）','FontSize',12);
title('图10: 各作物大类利润贡献变化趋势（问题2）','FontSize',13,'FontWeight','bold');
legend(categoryNames, 'Location','eastoutside','FontSize',8);
grid on; box on;
saveas(gcf, fullfile(outDir, 'fig10_category_profit.png'));
close;

%% 保存灵敏度分析数据表
fprintf('[11/12] 保存表数据...\n');
% 表1: 模型规模统计
modelStats = struct();
modelStats.numPlots = nPlots;
modelStats.numCrops = nCrops;
modelStats.numSeasons = nSeasons;
modelStats.numYears = T;
modelStats.varPerYear = 1062*2 + 8 + 41;  % x+y continuous+binary + u + z
modelStats.totalVars = modelStats.varPerYear * T;
modelStats.numConstraints = 9074;
modelStats.solveTime = [14.1, 9.4, 12.7, 39];
modelStats.MIPGap = 'Optimal (root node)';
save(fullfile(outDir, 'table_data.mat'), 'sensProfit', 'sensProfit2', ...
    'minAreaVals', 'costGrowthVals', 'modelStats', 'beanYears', ...
    'catProfit', 'categoryNames', 'catRanges');
fprintf('  表数据已保存\n');

fprintf('\n===== 图表生成完毕！共 10 张图 =====\n');
fprintf('  保存至: %s\n', outDir);
