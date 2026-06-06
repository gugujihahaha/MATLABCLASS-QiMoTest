%% solve_problem1.m
% 农作物种植策略优化建模 — 问题1：确定性优化 (2024~2030)
%
% 调用 model_builder 构建并求解 MILP 模型。
% 情景(1): 超额产量滞销浪费 (alpha=0)
% 情景(2): 超额产量按50%价格出售 (alpha=0.5)
%
% 依赖: Data/preprocessed_data.mat, Code/model_builder.m, YALMIP

clear; clc;

scriptDir = fileparts(mfilename('fullpath'));
if isempty(scriptDir), scriptDir = pwd; end
rootDir = fileparts(scriptDir);
cd(rootDir);

% 添加路径
addpath(scriptDir);
yalmipDir = fullfile(scriptDir, 'YALMIP-master');
if exist(yalmipDir, 'dir'), addpath(genpath(yalmipDir)); end

fprintf('========================================\n');
fprintf('  问题1：确定性优化建模 (2024~2030)\n');
fprintf('========================================\n\n');

%% 1. 加载数据
fprintf('[步骤 1] 加载预处理数据...\n');
load(fullfile(rootDir, 'Data', 'preprocessed_data.mat'));

requiredVars = {'allowed', 'yield', 'cost', 'price', 'Q', 'area', ...
    'bean_history', 'plotInfo', 'cropInfo', 'plotClasses', 'cropClasses'};
for k = 1:length(requiredVars)
    assert(exist(requiredVars{k}, 'var') == 1, ...
        '缺少变量: %s，请重新运行 preprocess_data.m', requiredVars{k});
end

fprintf('  数据加载成功。地块=%d, 作物=%d, 季节=%d\n', nPlots, nCrops, nSeasons);

%% 2. 参数设置
fprintf('[步骤 2] 设置参数与常量...\n');

T = 7;
yearLabels = 2024:2030;
minArea = 0.1;
alphaVals = [0, 0.5];
plotTypeCodes = plotInfo.typeCodes;

% 构建 extra 结构体
extra = struct();
extra.bean_all = cropClasses.bean_all;
extra.rice_id = cropClasses.rice;
extra.veg_first = cropClasses.veg_first;
extra.veg_second_D = cropClasses.veg_second_D;
extra.mushroom_ids = cropClasses.mushroom;
extra.veg_all = [cropClasses.veg_first, cropClasses.veg_second_D];

%% 3. 构造恒定参数（各年相同）
fprintf('[步骤 3] 构造逐年参数（2023年水平不变）...\n');

yield_by_year = cell(1, T);
cost_by_year = cell(1, T);
price_by_year = cell(1, T);

for t = 1:T
    yield_by_year{t} = yield;   % 54×41×2
    cost_by_year{t} = cost;     % 54×41×2
    price_by_year{t} = price;   % 41×1
end

%% 4. 求解两个情景
plotLabels = plotInfo.IDs;
cropLabels = cropInfo.names;
cropLabelsClean = cell(size(cropLabels));
for j = 1:length(cropLabels)
    s = cropLabels{j};
    cropLabelsClean{j} = iif(ischar(s), strtrim(s), num2str(s));
end

for sc = 1:2
    alpha = alphaVals(sc);
    fprintf('\n========================================\n');
    fprintf('  情景 %d: alpha = %.1f\n', sc, alpha);
    fprintf('========================================\n');

    [solution, totalProfit] = model_builder(...
        allowed, area, plotTypeCodes, ...
        yield_by_year, cost_by_year, price_by_year, Q, ...
        bean_history, minArea, alpha, extra);

    % 输出结果
    fprintf('\n  情景 %d 总利润: %.2f 元\n', sc, totalProfit);
    for t = 1:T
        fprintf('    %d: %.2f 元\n', yearLabels(t), solution.annualProfit(t));
    end

    % 写 Excel
    resultFile = fullfile(rootDir, 'Result', sprintf('result1_%d.xlsx', sc));
    for t = 1:T
        sheetName = num2str(yearLabels(t));
        tblData = cell(nPlots + 1, nCrops + 1);
        tblData{1, 1} = '地块\\作物';
        for j = 1:nCrops, tblData{1, j+1} = cropLabelsClean{j}; end
        for i = 1:nPlots
            tblData{i+1, 1} = plotLabels{i};
            for j = 1:nCrops
                tblData{i+1, j+1} = iif(solution.cropMatrix{t}(i, j) > 0, ...
                    solution.cropMatrix{t}(i, j), 0);
            end
        end
        writecell(tblData, resultFile, 'Sheet', sheetName);
    end

    % 汇总 Sheet
    summary = cell(T + 1, 3);
    summary{1,1} = '年份'; summary{1,2} = '年利润(元)'; summary{1,3} = '累计利润(元)';
    cum = 0;
    for t = 1:T
        cum = cum + solution.annualProfit(t);
        summary{t+1,1} = yearLabels(t);
        summary{t+1,2} = solution.annualProfit(t);
        summary{t+1,3} = cum;
    end
    writecell(summary, resultFile, 'Sheet', '汇总');

    fprintf('  结果已保存: %s\n', resultFile);

    % 保存 MAT
    matFile = fullfile(rootDir, 'Result', sprintf('result1_%d.mat', sc));
    xVal = solution.x; yVal = solution.y; uVal = solution.u;
    cropMatrix = solution.cropMatrix;
    annualProfit = solution.annualProfit;
    totalProfitVal = totalProfit;
    save(matFile, 'xVal', 'yVal', 'uVal', 'annualProfit', ...
        'totalProfitVal', 'yearLabels', 'cropMatrix');
end

fprintf('\n========================================\n');
fprintf('  问题1 求解完成！\n');
fprintf('========================================\n');

%% 辅助函数
function v = iif(cond, t, f)
    if cond, v = t; else, v = f; end
end
