%% model_builder.m
% 农作物种植策略优化建模 — 7年 MILP 模型构建与求解
%
% 输入参数：
%   allowed         - 54×41×2 logical, 地块-作物-季节允许性矩阵
%   area            - 54×1 double, 地块面积（亩）
%   plotTypeCodes   - 54×1 double, 地块类型代码 (1=平旱地,2=梯田,3=山坡地,
%                     4=水浇地,5=普通大棚,6=智慧大棚)
%   yield_by_year   - 1×7 cell, 每个为 54×41×2 double，逐年亩产量
%   cost_by_year    - 1×7 cell, 每个为 54×41×2 double，逐年种植成本
%   price_by_year   - 1×7 cell, 每个为 41×1 double，逐年销售单价
%   Q               - 41×1 double, 预期销售量上限（各年相同）
%   bean_history    - 54×1 double, 2023年各地块豆类种植标志 (0/1)
%   min_area        - double, 最小种植面积（亩）
%   alpha           - double, 超额产量处理系数 (0=浪费, 0.5=半价出售)
%   extra           - struct, 作物分类常量:
%       .bean_all, .rice_id, .veg_first, .veg_second_D, .mushroom_ids, .veg_all
%
% 输出：
%   solution        - struct:
%       .x{t}        - 每年各变量解（面积值，已过滤极小值）
%       .cropMatrix{t} - 每年 54×41 面积矩阵
%       .profit       - 总利润（元）
%       .annualProfit - 7×1 年利润
%       .status       - 求解状态字符串
%       .solveTime    - 求解耗时（秒）
%       .problem      - YALMIP 问题代码
%   profit          - 总利润标量

function [solution, profit] = model_builder(...
    allowed, area, plotTypeCodes, ...
    yield_by_year, cost_by_year, price_by_year, Q, ...
    bean_history, min_area, alpha, extra)

% 解包作物分类常量
bean_all = extra.bean_all;
rice_id = extra.rice_id;
veg_first = extra.veg_first;
veg_second_D = extra.veg_second_D;
mushroom_ids = extra.mushroom_ids;
veg_all = extra.veg_all;

% 地块类型常量
TYPE_A = 1; TYPE_B = 2; TYPE_C = 3;
TYPE_D = 4; TYPE_E = 5; TYPE_F = 6;

nPlots = size(allowed, 1);
nCrops = size(allowed, 2);
nSeasons = size(allowed, 3);
T = 7;  % 2024~2030

% 各地块类型索引
idx_A = find(plotTypeCodes == TYPE_A);
idx_B = find(plotTypeCodes == TYPE_B);
idx_C = find(plotTypeCodes == TYPE_C);
idx_D = find(plotTypeCodes == TYPE_D);
idx_E = find(plotTypeCodes == TYPE_E);
idx_F = find(plotTypeCodes == TYPE_F);
nD = length(idx_D);

%% 构建变量索引映射
idxAllowed = find(allowed);
[ii_all, jj_all, ss_all] = ind2sub(size(allowed), idxAllowed);
nVarPerYear = length(idxAllowed);

% 为每个地块预计算其对应变量索引
plotVarIdx = cell(nPlots, 2);
plotCropIdx = cell(nPlots, 2);
for v = 1:nVarPerYear
    i = ii_all(v); s = ss_all(v);
    plotVarIdx{i, s}(end+1) = v;
    plotCropIdx{i, s}(end+1) = jj_all(v);
end

% 预计算每个变量对应的地块面积
area_per_var = area(ii_all);

%% 定义 YALMIP 决策变量
x = cell(T, 1);   % 连续变量：种植面积
y = cell(T, 1);   % 二元变量：是否种植
u = cell(T, 1);   % D地块模式 (1=水稻, 0=蔬菜)
z = cell(T, 1);   % 超额产量

for t = 1:T
    x{t} = sdpvar(nVarPerYear, 1, 'full');
    y{t} = binvar(nVarPerYear, 1, 'full');
    u{t} = binvar(nD, 1, 'full');
    z{t} = sdpvar(nCrops, 1, 'full');
end

% 每年每种作物的总产量表达式
P = cell(T, nCrops);

%% 构建约束
constraints = [];

for t = 1:T
    yld_t = yield_by_year{t};  % 54×41×2
    cost_t = cost_by_year{t};

    % ---- (a) 土地利用约束 ----

    % A/B/C 地块：单季粮食，季节1总面积 == area(i)
    for idxTypeList = {idx_A, idx_B, idx_C}
        for k = 1:length(idxTypeList{1})
            i = idxTypeList{1}(k);
            vS1 = plotVarIdx{i, 1};
            if ~isempty(vS1)
                constraints = [constraints, sum(x{t}(vS1)) == area(i)];
            end
        end
    end

    % D 地块：水浇地 — 两季模式选择
    for d = 1:nD
        i = idx_D(d);
        vS1 = plotVarIdx{i, 1};  jS1 = plotCropIdx{i, 1};
        vS2 = plotVarIdx{i, 2};  jS2 = plotCropIdx{i, 2};

        % 两季总面积均等于 area(i)
        constraints = [constraints, sum(x{t}(vS1)) == area(i)];
        constraints = [constraints, sum(x{t}(vS2)) == area(i)];

        % u=1 (水稻模式): 非水稻季节1面积为0, 季节2全为0
        nonRiceS1 = vS1(jS1 ~= rice_id);
        if ~isempty(nonRiceS1)
            constraints = [constraints, sum(x{t}(nonRiceS1)) <= area(i) * (1 - u{t}(d))];
        end
        constraints = [constraints, sum(x{t}(vS2)) <= area(i) * (1 - u{t}(d))];

        % u=0 (蔬菜模式): 非蔬菜季节1为0, 非指定蔬菜季节2为0
        nonVegS1 = vS1(~ismember(jS1, veg_all));
        if ~isempty(nonVegS1)
            constraints = [constraints, sum(x{t}(nonVegS1)) <= area(i) * u{t}(d)];
        end
        nonVegS2 = vS2(~ismember(jS2, veg_second_D));
        if ~isempty(nonVegS2)
            constraints = [constraints, sum(x{t}(nonVegS2)) <= area(i) * u{t}(d)];
        end
    end

    % E 地块：普通大棚 — 第一季蔬菜17:34，第二季食用菌38:41
    for k = 1:length(idx_E)
        i = idx_E(k);
        vS1 = plotVarIdx{i, 1};  jS1 = plotCropIdx{i, 1};
        vS2 = plotVarIdx{i, 2};  jS2 = plotCropIdx{i, 2};

        constraints = [constraints, sum(x{t}(vS1)) == area(i)];
        constraints = [constraints, sum(x{t}(vS2)) == area(i)];

        nonVegS1 = vS1(~ismember(jS1, veg_first));
        if ~isempty(nonVegS1)
            constraints = [constraints, sum(x{t}(nonVegS1)) == 0];
        end
        nonMushS2 = vS2(~ismember(jS2, mushroom_ids));
        if ~isempty(nonMushS2)
            constraints = [constraints, sum(x{t}(nonMushS2)) == 0];
        end
    end

    % F 地块：智慧大棚 — 两季都蔬菜17:34
    for k = 1:length(idx_F)
        i = idx_F(k);
        vS1 = plotVarIdx{i, 1};  jS1 = plotCropIdx{i, 1};
        vS2 = plotVarIdx{i, 2};  jS2 = plotCropIdx{i, 2};

        constraints = [constraints, sum(x{t}(vS1)) == area(i)];
        constraints = [constraints, sum(x{t}(vS2)) == area(i)];

        nonVegS1 = vS1(~ismember(jS1, veg_first));
        if ~isempty(nonVegS1)
            constraints = [constraints, sum(x{t}(nonVegS1)) == 0];
        end
        nonVegS2 = vS2(~ismember(jS2, veg_first));
        if ~isempty(nonVegS2)
            constraints = [constraints, sum(x{t}(nonVegS2)) == 0];
        end
    end

    % ---- (b) 最小面积约束 ----
    for v = 1:nVarPerYear
        constraints = [constraints, ...
            min_area * y{t}(v) <= x{t}(v) <= area_per_var(v) * y{t}(v)];
    end

    % ---- (c) 产量计算与超额处理 ----
    for j = 1:nCrops
        cropVarIdx = find(jj_all == j);
        if isempty(cropVarIdx)
            P{t, j} = 0;
            continue;
        end

        % 构建产量表达式
        yld = zeros(length(cropVarIdx), 1);
        for kv = 1:length(cropVarIdx)
            v = cropVarIdx(kv);
            yld(kv) = yld_t(ii_all(v), j, ss_all(v));
        end
        P_expr = yld' * x{t}(cropVarIdx);
        P{t, j} = P_expr;

        % 超额约束
        constraints = [constraints, z{t}(j) >= P_expr - Q(j)];
        constraints = [constraints, z{t}(j) >= 0];
    end
end

%% 轮作豆类约束 (跨年)
numWindows = 6;
for i = 1:nPlots
    beanVarIdx_i = [];
    for v = 1:nVarPerYear
        if ii_all(v) == i && ismember(jj_all(v), bean_all)
            beanVarIdx_i(end+1) = v;
        end
    end
    if isempty(beanVarIdx_i), continue; end

    for w = 1:numWindows
        beanWindowSum = 0;
        if w == 1
            % 窗口 2023-2025
            beanWindowSum = bean_history(i);
            for tt = 1:2
                beanWindowSum = beanWindowSum + sum(y{tt}(beanVarIdx_i));
            end
        else
            % 窗口 (2023+w-1) ~ (2023+w+1)
            for tt = (w-1):min(w+1, T)
                beanWindowSum = beanWindowSum + sum(y{tt}(beanVarIdx_i));
            end
        end
        constraints = [constraints, beanWindowSum >= 1];
    end
end

%% 目标函数
totalRevenue = 0;
totalExcessPenalty = 0;
totalCost = 0;

for t = 1:T
    prc_t = price_by_year{t};
    cst_t = cost_by_year{t};

    for j = 1:nCrops
        if isa(P{t, j}, 'sdpvar')
            totalRevenue = totalRevenue + prc_t(j) * P{t, j};
            totalExcessPenalty = totalExcessPenalty + (1 - alpha) * prc_t(j) * z{t}(j);
        end
    end

    for v = 1:nVarPerYear
        i = ii_all(v); j = jj_all(v); s = ss_all(v);
        totalCost = totalCost + cst_t(i, j, s) * x{t}(v);
    end
end

Profit = totalRevenue - totalExcessPenalty - totalCost;

%% 求解
ops = sdpsettings(...
    'solver', 'intlinprog', ...
    'verbose', 1, ...
    'savesolveroutput', 1);
ops.intlinprog.MaxTime = 600;
ops.intlinprog.RelativeGapTolerance = 0.02;

fprintf('  约束数量: %d, 开始求解（时限600s, 间隙2%%）...\n', length(constraints));
tic;
sol_result = optimize(constraints, -Profit, ops);
elapsed = toc;

%% 封装结果
solution = struct();
solution.status = sol_result.info;
solution.problem = sol_result.problem;
solution.solveTime = elapsed;

if sol_result.problem ~= 0 && sol_result.problem ~= 4
    % 4 = numerical problems, might still have a solution
    fprintf('  警告: 求解器返回问题代码 %d: %s\n', sol_result.problem, yalmiperror(sol_result.problem));
end

% 提取求解值
xVal = cell(T, 1);
yVal = cell(T, 1);
uVal = cell(T, 1);
cropMatrix = cell(T, 1);

for t = 1:T
    xVal{t} = value(x{t});
    yVal{t} = value(y{t});
    uVal{t} = value(u{t});

    % 滤除极小值
    xVal{t}(abs(xVal{t}) < 1e-6) = 0;
    yVal{t}(abs(yVal{t}) < 0.5) = 0;

    % 构建作物面积矩阵
    cropMatrix{t} = zeros(nPlots, nCrops);
    for v = 1:nVarPerYear
        if xVal{t}(v) > 1e-6
            cropMatrix{t}(ii_all(v), jj_all(v)) = ...
                cropMatrix{t}(ii_all(v), jj_all(v)) + xVal{t}(v);
        end
    end
end

solution.x = xVal;
solution.y = yVal;
solution.u = uVal;
solution.cropMatrix = cropMatrix;

% 计算年利润和总利润
annualProfit = zeros(T, 1);
totalProfit = 0;

for t = 1:T
    prc_t = price_by_year{t};
    cst_t = cost_by_year{t};
    yld_t = yield_by_year{t};

    rev_t = 0; excessPen_t = 0; costSum_t = 0;

    for j = 1:nCrops
        if isa(P{t, j}, 'sdpvar')
            Pval = value(P{t, j});
            zval = value(z{t}(j));
            rev_t = rev_t + prc_t(j) * Pval;
            excessPen_t = excessPen_t + (1 - alpha) * prc_t(j) * zval;
        end
    end

    for v = 1:nVarPerYear
        if xVal{t}(v) > 0
            i = ii_all(v); j = jj_all(v); s = ss_all(v);
            costSum_t = costSum_t + cst_t(i, j, s) * xVal{t}(v);
        end
    end

    annualProfit(t) = rev_t - excessPen_t - costSum_t;
    totalProfit = totalProfit + annualProfit(t);
end

solution.annualProfit = annualProfit;
solution.totalProfit = totalProfit;

profit = totalProfit;

% 存储索引映射以便外部使用
solution.ii_all = ii_all;
solution.jj_all = jj_all;
solution.ss_all = ss_all;

fprintf('  求解完成，耗时 %.1f 秒，总利润 %.2f 元\n', elapsed, totalProfit);

end
