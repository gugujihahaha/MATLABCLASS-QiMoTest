%% regenerate_all_figures.m
% 重新生成所有论文图表 — 使用正确的SimHei字体确保中文不乱码
clear; clc;

scriptDir = fileparts(mfilename('fullpath'));
if isempty(scriptDir), scriptDir = pwd; end
rootDir = fileparts(scriptDir); cd(rootDir);
addpath(genpath(fullfile(scriptDir, 'YALMIP-master'))); addpath(scriptDir);

outDir = fullfile(rootDir, 'Result');
if ~exist(outDir,'dir'), mkdir(outDir); end

% 设置默认字体
set(0, 'DefaultAxesFontName', 'SimHei');
set(0, 'DefaultTextFontName', 'SimHei');

%% 加载数据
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

yearLabels = 2024:2030; T = 7;
plotIDs = plotInfo.IDs;
cropNamesShort = cell(nCrops,1);
for j = 1:nCrops
    nm = cropInfo.names{j};
    if ischar(nm), cropNamesShort{j}=strtrim(nm); else cropNamesShort{j}=''; end
end

typeNames = {'平旱地','梯田','山坡地','水浇地','普通大棚','智慧大棚'};

fprintf('开始重新生成所有图表...\n');

%% Fig1: 问题1利润对比
fprintf('[1/10] 问题1利润对比\n');
figure('Position',[50 50 900 500],'Color','w','Visible','off');
b = bar(yearLabels, [p1s1_profit(:)/1e4, p1s2_profit(:)/1e4], 0.8);
b(1).FaceColor = [0.25 0.55 0.85]; b(2).FaceColor = [0.85 0.33 0.25];
set(gca,'FontName','SimHei','FontSize',11);
xlabel('年份','FontName','SimHei','FontSize',12);
ylabel('年利润 (万元)','FontName','SimHei','FontSize',12);
legend('情景(1) 滞销浪费','情景(2) 半价出售','Location','northwest','FontName','SimHei','FontSize',10);
title('图1: 问题1两种情景下2024-2030年利润对比','FontName','SimHei','FontSize',13);
grid on; box on;
saveas(gcf, fullfile(outDir, 'fig1_profit_comparison.png')); close;

%% Fig2: 2026年种植结构热力图
fprintf('[2/10] 种植结构热力图\n');
cm26 = p1s2_crop{3};
activePlots = find(sum(cm26,2)>0.01);
activeCrops = find(sum(cm26,1)>0.01);
dataHeat = cm26(activePlots, activeCrops);
figure('Position',[50 50 1200 600],'Color','w','Visible','off');
imagesc(dataHeat); colormap(flipud(hot)); colorbar;
caxis([0 max(dataHeat(:))*0.8]);
set(gca,'FontName','SimHei','FontSize',7,...
    'XTick',1:length(activeCrops),'XTickLabel',cropNamesShort(activeCrops),...
    'YTick',1:length(activePlots),'YTickLabel',plotIDs(activePlots));
xtickangle(45);
title('图2: 2026年地块-作物种植面积热力图','FontName','SimHei','FontSize',13);
xlabel('作物','FontName','SimHei','FontSize',11);
ylabel('地块','FontName','SimHei','FontSize',11);
saveas(gcf, fullfile(outDir, 'fig2_heatmap.png')); close;

%% Fig3: 各类型地块种植结构饼图
fprintf('[3/10] 种植结构饼图\n');
typeIndices = {plotClasses.A, plotClasses.B, plotClasses.C, ...
    plotClasses.D, plotClasses.E, plotClasses.F};
figure('Position',[50 50 1000 550],'Color','w','Visible','off');
for pt = 1:6
    subplot(2,3,pt);
    idx = typeIndices{pt};
    totalByCrop = sum(cm26(idx,:), 1);
    [sortedArea, sortOrder] = sort(totalByCrop, 'descend');
    topN = min(5, sum(sortedArea > 0.001));
    if topN == 0, title(typeNames{pt},'FontName','SimHei'); continue; end
    topCrops = sortOrder(1:topN);
    otherArea = sum(totalByCrop) - sum(sortedArea(1:topN));
    pieData = [sortedArea(1:topN)'; otherArea];
    pieLabels = cell(topN+1,1);
    for kk = 1:topN, pieLabels{kk} = cropNamesShort{topCrops(kk)}; end
    pieLabels{end} = '其他';
    if otherArea < 1e-6, pieData = pieData(1:topN); pieLabels = pieLabels(1:topN); end
    pie(pieData, pieLabels);
    title(sprintf('%s (%.0f亩)', typeNames{pt}, sum(area(idx))), 'FontName','SimHei','FontSize',10);
end
sgtitle('图3: 各类型地块作物种植面积占比','FontName','SimHei','FontSize',13);
saveas(gcf, fullfile(outDir, 'fig3_pie_by_type.png')); close;

%% Fig4: 问题2收入/成本/利润趋势
fprintf('[4/10] 问题2趋势图\n');
rev_est = zeros(T,1); cost_est = zeros(T,1);
for t = 1:T
    cm_t = p2_crop{t};
    for i = 1:nPlots
        for j = 1:nCrops
            if cm_t(i,j) > 0
                cost_est(t) = cost_est(t) + cm_t(i,j) * cost(i,j,1) * (1+0.05)^(t-1);
            end
        end
    end
end
rev_est = p2_profit + cost_est;

figure('Position',[50 50 900 500],'Color','w','Visible','off');
yyaxis left;
h1 = plot(yearLabels, rev_est/1e4, 'b-o', 'LineWidth',1.8, 'MarkerSize',8); hold on;
h2 = plot(yearLabels, cost_est/1e4, 'r-s', 'LineWidth',1.8, 'MarkerSize',8);
ylabel('金额 (万元)','FontName','SimHei','FontSize',12);
yyaxis right;
h3 = plot(yearLabels, p2_profit/1e4, 'g-^', 'LineWidth',2, 'MarkerSize',8, 'MarkerFaceColor','g');
ylabel('利润 (万元)','FontName','SimHei','FontSize',12);
set(gca,'FontName','SimHei','FontSize',11);
legend([h1,h2,h3],{'总收入','总成本','净利润'},'Location','northwest','FontName','SimHei','FontSize',10);
xlabel('年份','FontName','SimHei','FontSize',12);
title('图4: 问题2收入、成本与利润变化趋势','FontName','SimHei','FontSize',13);
grid on; box on;
saveas(gcf, fullfile(outDir, 'fig4_p2_trend.png')); close;

%% Fig5: 问题3利润直方图
fprintf('[5/10] 利润分布直方图\n');
if exist('profit_sim','var') && sum(~isnan(profit_sim)) > 0
    profit_valid = profit_sim(~isnan(profit_sim));
    figure('Position',[50 50 900 500],'Color','w','Visible','off');
    histogram(profit_valid/1e4, 10, 'FaceColor',[0.3 0.6 0.9], 'EdgeColor','k','LineWidth',0.8); hold on;
    xline(profit_det/1e4, 'r--', 'LineWidth',2.5);
    xline(mean(profit_valid)/1e4, 'b-', 'LineWidth',2.5);
    set(gca,'FontName','SimHei','FontSize',11);
    xlabel('总利润 (万元)','FontName','SimHei','FontSize',12);
    ylabel('频数','FontName','SimHei','FontSize',12);
    title(sprintf('图5: 随机模拟利润分布 (S=%d)', length(profit_valid)), 'FontName','SimHei','FontSize',13);
    legend({'情景频数', sprintf('问题2利润=%.0f万', profit_det/1e4), ...
        sprintf('随机均值=%.0f万', mean(profit_valid)/1e4)}, ...
        'Location','northwest','FontName','SimHei','FontSize',10);
    grid on; box on;
    saveas(gcf, fullfile(outDir, 'fig5_profit_histogram.png')); close;
end

%% Fig6: 最小面积灵敏度
fprintf('[6/10] 最小面积灵敏度图\n');
if exist('sensProfit','var') && ~isnan(sensProfit(1))
    figure('Position',[50 50 800 450],'Color','w','Visible','off');
    plot(minAreaVals, sensProfit/1e4, 'b-o', 'LineWidth',1.8, 'MarkerSize',10, 'MarkerFaceColor','b'); hold on;
    if length(sensProfit)>=2 && sensProfit(2)>0
        plot(minAreaVals(2), sensProfit(2)/1e4, 'r*', 'MarkerSize',15);
    end
    set(gca,'FontName','SimHei','FontSize',11);
    xlabel('最小种植面积 (亩)','FontName','SimHei','FontSize',12);
    ylabel('总利润 (万元)','FontName','SimHei','FontSize',12);
    title('图6: 最小种植面积参数灵敏度分析','FontName','SimHei','FontSize',13);
    legend({'利润','基准值(0.1亩)'},'Location','best','FontName','SimHei','FontSize',10);
    grid on; box on;
    saveas(gcf, fullfile(outDir, 'fig6_sensitivity_minarea.png')); close;
end

%% Fig7: 成本增长率灵敏度
fprintf('[7/10] 成本灵敏度图\n');
if exist('sensProfit2','var') && ~isnan(sensProfit2(1))
    figure('Position',[50 50 800 450],'Color','w','Visible','off');
    plot(costGrowthVals*100, sensProfit2/1e4, 'r-s', 'LineWidth',1.8, 'MarkerSize',10, 'MarkerFaceColor','r'); hold on;
    plot(5, sensProfit2(3)/1e4, 'b*', 'MarkerSize',15);
    set(gca,'FontName','SimHei','FontSize',11);
    xlabel('成本年增长率 (%)','FontName','SimHei','FontSize',12);
    ylabel('总利润 (万元)','FontName','SimHei','FontSize',12);
    title('图7: 种植成本增长率灵敏度分析','FontName','SimHei','FontSize',13);
    legend({'利润','基准值(5%)'},'Location','best','FontName','SimHei','FontSize',10);
    grid on; box on;
    saveas(gcf, fullfile(outDir, 'fig7_sensitivity_cost.png')); close;
end

%% Fig8: 轮作豆类统计
fprintf('[8/10] 轮作豆类统计\n');
beanYears = zeros(6,T);
for t = 1:T
    cm = p1s2_crop{t};
    for pt = 1:6
        idxPlots = find(plotInfo.typeCodes == pt);
        totalBean = 0;
        for ii = 1:length(idxPlots)
            i = idxPlots(ii);
            if sum(cm(i, [1:5, 17:19])) > 0.01, totalBean = totalBean + 1; end
        end
        beanYears(pt, t) = totalBean;
    end
end
figure('Position',[50 50 900 500],'Color','w','Visible','off');
colors = lines(6);
for pt = 1:6
    plot(yearLabels, beanYears(pt,:), 'o-', 'Color', colors(pt,:), ...
        'LineWidth',1.5, 'MarkerSize',8, 'MarkerFaceColor', colors(pt,:)); hold on;
end
set(gca,'FontName','SimHei','FontSize',11);
xlabel('年份','FontName','SimHei','FontSize',12);
ylabel('种植豆类地块数','FontName','SimHei','FontSize',12);
title('图8: 各类型地块种植豆类的地块数量','FontName','SimHei','FontSize',13);
legend(typeNames, 'Location','eastoutside','FontName','SimHei','FontSize',8);
grid on; box on;
saveas(gcf, fullfile(outDir, 'fig8_bean_rotation.png')); close;

%% Fig9: 种植面积对比
fprintf('[9/10] 种植面积对比\n');
totalArea_p1 = zeros(T,1); totalArea_p2 = zeros(T,1);
for t = 1:T
    totalArea_p1(t) = sum(p1s2_crop{t}(:));
    totalArea_p2(t) = sum(p2_crop{t}(:));
end
figure('Position',[50 50 800 450],'Color','w','Visible','off');
plot(yearLabels, totalArea_p1, 'b-o', 'LineWidth',1.5,'MarkerSize',8); hold on;
plot(yearLabels, totalArea_p2, 'r-s', 'LineWidth',1.5,'MarkerSize',8);
yline(sum(area)+sum(area(plotInfo.typeCodes>=4)), 'k--','LineWidth',1);
set(gca,'FontName','SimHei','FontSize',11);
xlabel('年份','FontName','SimHei','FontSize',12);
ylabel('总种植面积 (亩)','FontName','SimHei','FontSize',12);
title('图9: 问题1与问题2总种植面积对比','FontName','SimHei','FontSize',13);
legend({'问题1(恒定参数)','问题2(时变参数)','理论最大面积'},'Location','best','FontName','SimHei','FontSize',10);
grid on; box on;
saveas(gcf, fullfile(outDir, 'fig9_area_comparison.png')); close;

%% Fig10: 作物大类利润
fprintf('[10/10] 作物大类利润贡献\n');
catNames = {'粮食豆类(1-5)','粮食谷物(6-16)','蔬菜豆类(17-19)','蔬菜(20-34)','二季菜(35-37)','食用菌(38-41)'};
catRanges = {1:5,6:16,17:19,20:34,35:37,38:41};
catProfit = zeros(6,T);
for c = 1:6
    for t = 1:T
        cm = p2_crop{t};
        for j = catRanges{c}
            for i = 1:54
                if cm(i,j) > 0.001
                    yld = yield(i,j,1) * (1+0.075*double(j==6||j==7))^(t-1);
                    prc = price(j);
                    if j>=17&&j<=37, prc=prc*(1+0.05)^(t-1); end
                    if j==41, prc=prc*(1-0.05)^(t-1);
                    elseif j>=38&&j<=40, prc=prc*(1-0.03)^(t-1); end
                    cst = cost(i,j,1)*(1+0.05)^(t-1);
                    catProfit(c,t)=catProfit(c,t)+cm(i,j)*(yld*prc-cst);
                end
            end
        end
    end
end
figure('Position',[50 50 900 500],'Color','w','Visible','off');
area(yearLabels, catProfit'/1e4, 'LineWidth',0.5);
set(gca,'FontName','SimHei','FontSize',11);
xlabel('年份','FontName','SimHei','FontSize',12);
ylabel('利润贡献 (万元)','FontName','SimHei','FontSize',12);
title('图10: 各作物大类利润贡献变化趋势(问题2)','FontName','SimHei','FontSize',13);
legend(catNames, 'Location','eastoutside','FontName','SimHei','FontSize',8);
grid on; box on;
saveas(gcf, fullfile(outDir, 'fig10_category_profit.png')); close;

fprintf('\n===== 全部图表生成完毕 (10张) =====\n');
% 列出所有图片
d = dir(fullfile(outDir, 'fig*.png'));
for k = 1:length(d)
    fprintf('  %s (%d bytes)\n', d(k).name, d(k).bytes);
end
