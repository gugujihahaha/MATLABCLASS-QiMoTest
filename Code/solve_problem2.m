%% solve_problem2.m
% 农作物种植策略优化建模 — 问题2：不确定性优化 (2024~2030)
%
% 根据题目给出的不确定性趋势，逐年调整亩产量、种植成本和销售价格，
% 然后调用 model_builder 构建并求解 MILP 模型。
%
% 不确定性因素：
%   - 小麦、玉米预期产量：每年 +5%~+10%（取中值7.5%增长）
%   - 其他作物预期产量：相对2023年 ±5%（期望为0，不调整）
%   - 亩产量：每年 ±10%（期望为0，不调整）
%   - 种植成本：平均每年 +5%
%   - 粮食销售价格：基本稳定（不变）
%   - 蔬菜销售价格：平均每年 +5%
%   - 食用菌销售价格：每年 -1%~-5%（取中值-3%），木耳每年 -5%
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
fprintf('  问题2：不确定性优化建模 (2024~2030)\n');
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

fprintf('  数据加载成功。\n');

%% 2. 查找特定作物编号（注意：使用字节匹配避免编码问题）
fprintf('[步骤 2] 查找特定作物编号...\n');

cropNames = cropInfo.names;
wheat_id = 6;    % 小麦 — fixed ID from data
corn_id = 7;     % 玉米 — fixed ID from data
woodear_id = []; % 木耳 — find by matching garbled name bytes

% 验证 wheat 和 corn ID
% 尝试通过名称字节匹配找到木耳
for j = 1:nCrops
    nm = cropNames{j};
    if ~ischar(nm), continue; end
    nm = strtrim(nm);

    % 木耳 GBK: C4 BE B6 FA (4 bytes)
    b = uint8(nm);
    if length(b) >= 4
        % 检查是否匹配 '木耳' (0xC4BE, 0xB6FA)
        if b(1)==196 && b(2)==190 && b(3)==182 && b(4)==250
            woodear_id = j;
        end
    end
end

% 如果字节匹配失败，使用已知ID
if isempty(woodear_id)
    woodear_id = 41;  % 木耳 is crop 41
    fprintf('  注意: 使用硬编码木耳ID=%d\n', woodear_id);
end

% 验证ID范围
assert(wheat_id >= 1 && wheat_id <= nCrops, '小麦ID超出范围');
assert(corn_id >= 1 && corn_id <= nCrops, '玉米ID超出范围');
assert(woodear_id >= 1 && woodear_id <= nCrops, '木耳ID超出范围');

fprintf('  小麦: 作物 %d, 玉米: 作物 %d, 木耳: 作物 %d\n', wheat_id, corn_id, woodear_id);

% 其他食用菌（38~41中排除木耳）
other_fungi_ids = setdiff(cropClasses.mushroom, woodear_id);
fprintf('  其他食用菌(非木耳): %s\n', mat2str(other_fungi_ids));

%% 3. 参数设置
fprintf('[步骤 3] 构建逐年参数...\n');

T = 7;
yearLabels = 2024:2030;
minArea = 0.1;
alpha = 0.5;  % 问题2默认按50%打折处理超额产量
plotTypeCodes = plotInfo.typeCodes;

% 基础数据
base_yield = yield;    % 54×41×2
base_cost = cost;      % 54×41×2
base_price = price;    % 41×1

% 构造 extra 结构体
extra = struct();
extra.bean_all = cropClasses.bean_all;
extra.rice_id = cropClasses.rice;
extra.veg_first = cropClasses.veg_first;
extra.veg_second_D = cropClasses.veg_second_D;
extra.mushroom_ids = cropClasses.mushroom;
extra.veg_all = [cropClasses.veg_first, cropClasses.veg_second_D];

% 逐年生成参数
yield_by_year = cell(1, T);
cost_by_year = cell(1, T);
price_by_year = cell(1, T);

% 增长率参数
wheat_corn_yield_growth = 0.075;   % 小麦/玉米亩产量年增7.5%（5~10%中值）
cost_growth = 0.05;                 % 成本年增5%
veg_price_growth = 0.05;            % 蔬菜价格年增5%
fungi_price_decline = 0.03;         % 一般食用菌价格年降3%（-1%~-5%中值）
woodear_price_decline = 0.05;       % 木耳价格年降5%

% 作物分类
grain_ids = cropClasses.grain;          % 6:16 粮食
veg_all_ids = extra.veg_all;             % 17:37 所有蔬菜
mushroom_ids = cropClasses.mushroom;     % 38:41 食用菌

for t = 1:T
    yr = t - 1;  % 相对于2023的年数（t=1→0, t=7→6）

    % --- 亩产量 ---
    yld_t = base_yield;

    % 小麦亩产量增长
    for s = 1:nSeasons
        yld_t(:, wheat_id, s) = base_yield(:, wheat_id, s) * (1 + wheat_corn_yield_growth)^yr;
    end

    % 玉米亩产量增长
    for s = 1:nSeasons
        yld_t(:, corn_id, s) = base_yield(:, corn_id, s) * (1 + wheat_corn_yield_growth)^yr;
    end

    % 其他作物亩产量不变（±5%和±10%波动期望为0）

    yield_by_year{t} = yld_t;

    % --- 种植成本 ---
    % 所有地块、所有作物成本每年 +5%
    cost_by_year{t} = base_cost * (1 + cost_growth)^yr;

    % --- 销售价格 ---
    prc_t = base_price;

    % 粮食价格不变 (crops 1-16)
    % (保持原值)

    % 蔬菜价格每年 +5% (crops 17-37)
    prc_t(veg_all_ids) = base_price(veg_all_ids) * (1 + veg_price_growth)^yr;

    % 食用菌价格：
    %   木耳每年 -5%
    prc_t(woodear_id) = base_price(woodear_id) * (1 - woodear_price_decline)^yr;
    %   其他食用菌每年 -3%
    prc_t(other_fungi_ids) = base_price(other_fungi_ids) * (1 - fungi_price_decline)^yr;

    price_by_year{t} = prc_t;

    % 输出第1年和最后1年的关键参数
    if t == 1 || t == T
        fprintf('  %d: 小麦亩产=%.0f (A1), 玉米亩产=%.0f (A2), 成本系数=%.2f\n', ...
            yearLabels(t), yld_t(1, wheat_id, 1), yld_t(2, corn_id, 1), ...
            (1 + cost_growth)^yr);
        fprintf('     小麦价格=%.2f, 蔬菜(17)价格=%.2f, 木耳价格=%.2f, 香菇(39)价格=%.2f\n', ...
            prc_t(wheat_id), prc_t(17), prc_t(woodear_id), prc_t(other_fungi_ids(1)));
    end
end

%% 4. 求解
fprintf('\n[步骤 4] 调用 model_builder 求解...\n');

[solution, totalProfit] = model_builder(...
    allowed, area, plotTypeCodes, ...
    yield_by_year, cost_by_year, price_by_year, Q, ...
    bean_history, minArea, alpha, extra);

fprintf('\n========================================\n');
fprintf('  问题2 求解结果\n');
fprintf('========================================\n');
fprintf('  总利润: %.2f 元\n', totalProfit);
fprintf('  求解状态: %s\n', solution.status);
fprintf('  求解耗时: %.1f 秒\n', solution.solveTime);
fprintf('\n  年利润:\n');
for t = 1:T
    fprintf('    %d: %.2f 元\n', yearLabels(t), solution.annualProfit(t));
end

%% 5. 保存结果
fprintf('\n[步骤 5] 保存结果...\n');

plotLabels = plotInfo.IDs;
cropLabels = cropInfo.names;
cropLabelsClean = cell(size(cropLabels));
for j = 1:length(cropLabels)
    s = cropLabels{j};
    cropLabelsClean{j} = iif(ischar(s), strtrim(s), num2str(s));
end

resultFile = fullfile(rootDir, 'Result', 'result2.xlsx');

% 删除已有文件（确保干净写入）
if exist(resultFile, 'file'), delete(resultFile); end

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
summary = cell(T + 1, 4);
summary{1,1} = '年份';
summary{1,2} = '年利润(元)';
summary{1,3} = '累计利润(元)';
summary{1,4} = '备注';
cum = 0;
for t = 1:T
    cum = cum + solution.annualProfit(t);
    summary{t+1,1} = yearLabels(t);
    summary{t+1,2} = solution.annualProfit(t);
    summary{t+1,3} = cum;
    summary{t+1,4} = sprintf('小麦产率=%.1f%%, 成本系数=%.2f', ...
        (1+wheat_corn_yield_growth)^(t-1)*100, (1+cost_growth)^(t-1));
end
writecell(summary, resultFile, 'Sheet', '汇总');

fprintf('  结果已保存: %s\n', resultFile);

% 保存 MAT
matFile = fullfile(rootDir, 'Result', 'result2.mat');
xVal = solution.x; yVal = solution.y; uVal = solution.u;
cropMatrix = solution.cropMatrix;
annualProfit = solution.annualProfit;
totalProfitVal = totalProfit;
save(matFile, 'xVal', 'yVal', 'uVal', 'annualProfit', ...
    'totalProfitVal', 'yearLabels', 'cropMatrix');
fprintf('  MAT 结果: %s\n', matFile);

fprintf('\n========================================\n');
fprintf('  问题2 求解完成！\n');
fprintf('========================================\n');

%% 辅助函数
function v = iif(cond, t, f)
    if cond, v = t; else, v = f; end
end
