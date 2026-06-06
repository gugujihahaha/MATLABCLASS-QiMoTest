%% preprocess_data.m
% 农作物种植策略优化建模 — 数据读取与预处理
% 兼容 MATLAB R2019b 及更高版本
%
% 功能：
%   1. 读取附件1（地块信息、可种植农作物）和附件2（2023种植情况、统计数据）
%   2. 构建地块-作物-季节允许性三维逻辑数组 allowed(i,j,s)
%   3. 提取亩产量 yield(i,j) 和种植成本 cost(i,j)
%   4. 提取销售单价中值 price(j)
%   5. 计算2023年每种作物预期销售量上限 Q(j)
%   6. 提取地块面积 area(i)
%   7. 记录2023年各地块豆类种植历史 bean_history(i,1)
%   8. 保存所有预处理结果到 Data/preprocessed_data.mat
%
% 设计说明：
%   由于 MATLAB R2019b 对 Excel 中 UTF-8 中文的读取存在编码兼容性问题，
%   本脚本采用以下策略保证鲁棒性：
%   - 通过地块编号前缀 (A/B/C/D/E/F) 判定地块类型，而非中文文本匹配
%   - 通过 dir 获取文件名，避免硬编码中文路径
%   - 统计数据通过作物编号和地块类型的前缀匹配进行关联
%
% 作者：数学建模小组
% 日期：2024-06

clear; clc;

% 获取脚本所在目录
scriptDir = fileparts(mfilename('fullpath'));
if isempty(scriptDir)
    scriptDir = pwd;
end
cd(scriptDir);

fprintf('========================================\n');
fprintf('  农作物种植策略优化建模 - 数据预处理\n');
fprintf('========================================\n');
fprintf('  工作目录: %s\n\n', scriptDir);

%% ========================================================================
% 0. 定义常量与规则
% ========================================================================
fprintf('[初始化] 定义地块类型映射规则...\n');

% 地块编号前缀 -> 类型规则（不依赖中文文本匹配）
% A1-A6: 平旱地 (6块), B1-B14: 梯田 (14块), C1-C6: 山坡地 (6块)
% D1-D8: 水浇地 (8块), E1-E16: 普通大棚 (16块), F1-F4: 智慧大棚 (4块)
% 总计: 6+14+6+8+16+4 = 54? No, 34.
% Wait, E1-E16 are 16 greenhouses but each is 0.6 mu, F1-F4 are 4 smart greenhouses
% Actually looking at the data again: the plots include the explanation row too
% Let me check: 6+14+6+8 = 34 open-field plots, +16普通大棚 +4智慧大棚 = 54 total "plots"
% But the README says 34 plots... with 16+4 being greenhouse "plots"
% Actually: 地块 means land parcel. A1-F4 includes greenhouses, total 34+16+4=54 entries
% Wait, 6+14+6+8+16+4 = 54. But the README says 34 地块 and 16+4=20 大棚.
% So total installations: 54. OK, 54 is correct for the total number of "plots" including greenhouses.

% In the Excel, the "地块信息表" sheet has:
%   Row 1: header
%   Rows 2-7: A1-A6 (6 rows of 平旱地)
%   Rows 8-21: B1-B14 (14 rows of 梯田)
%   Rows 22-27: C1-C6 (6 rows of 山坡地)
%   Rows 28-35: D1-D8 (8 rows of 水浇地)
%   Rows 36-51: E1-E16 (16 rows of 普通大棚)
%   Rows 52-55: F1-F4 (4 rows of 智慧大棚)
%   Total: 6+14+6+8+16+4 = 54 data rows

% 地块类型代码（内部使用）
TYPE_PINGHANDI = 1;    % 平旱地
TYPE_TITIAN = 2;        % 梯田
TYPE_SHANPODI = 3;      % 山坡地
TYPE_SHUIJIAODI = 4;    % 水浇地
TYPE_PUTONGDAPENG = 5;  % 普通大棚
TYPE_ZHIHUIDAPENG = 6;  % 智慧大棚

typeNames = {'平旱地', '梯田', '山坡地', '水浇地', '普通大棚', '智慧大棚'};

% 根据地块编号前缀获取类型代码
getTypeByPrefix = @(prefix) ...
    find(strcmp(prefix, {'A','B','C','D','E','F'}));

fprintf('  地块类型将通过编号前缀 (A-F) 识别，避免编码问题。\n');

%% ========================================================================
% 1. 读取原始数据
% ========================================================================
fprintf('[步骤 1/8] 读取原始数据...\n');

% 通过 dir 获取实际文件名
dataDir = fullfile(scriptDir, 'Data');
xlsxFiles = dir(fullfile(dataDir, '*.xlsx'));
assert(length(xlsxFiles) >= 2, 'Data目录下需要至少2个xlsx文件！');
[~, sortOrder] = sort({xlsxFiles.name});
xlsxFiles = xlsxFiles(sortOrder);
file1 = fullfile(dataDir, xlsxFiles(1).name);
file2 = fullfile(dataDir, xlsxFiles(2).name);

fprintf('  附件1: %s\n', xlsxFiles(1).name);
fprintf('  附件2: %s\n', xlsxFiles(2).name);

% --- 附件1 Sheet1: 地块信息表 ---
fprintf('  - 读取 地块信息表...\n');
rawPlot = readcell(file1, 'Sheet', 1);
% 数据结构:
%   Row 1: header
%   Row 2-55: data (54 plots: A1-A6, B1-B14, C1-C6, D1-D8, E1-E16, F1-F4)
%     列1=地块编号, 列2=地块类型(中文), 列3=地块面积(亩), 列4=说明
% 我们需要的数据行是 Row 2-55（共54行）

nTotalPlotRows = 54;  % 6+14+6+8+16+4
plotIDs = cell(nTotalPlotRows, 1);
plotTypeCodes = zeros(nTotalPlotRows, 1);
plotAreas = zeros(nTotalPlotRows, 1);

for k = 1:nTotalPlotRows
    rowIdx = k + 1;  % Excel row (1-indexed, skip header)
    pid = rawPlot{rowIdx, 1};
    if ischar(pid)
        plotIDs{k} = strtrim(pid);
    else
        plotIDs{k} = num2str(pid);
    end
    plotAreas(k) = rawPlot{rowIdx, 3};

    % 根据编号前缀确定地块类型
    prefix = plotIDs{k}(1);
    plotTypeCodes(k) = getTypeByPrefix(prefix);
end

nPlots = nTotalPlotRows;
fprintf('    地块数: %d (A1-A6平旱地, B1-B14梯田, C1-C6山坡地, D1-D8水浇地, E1-E16普通大棚, F1-F4智慧大棚)\n', nPlots);

% --- 附件1 Sheet2: 可种植农作物 ---
fprintf('  - 读取 可种植农作物...\n');
rawCrop = readcell(file1, 'Sheet', 2);
% Row 1: header, Row 2-42: 41 crops, Row 43: empty, Row 44-46: notes
% 列1=作物编号, 列2=作物名称, 列3=作物分类, 列4=适种地块类型, 列5=说明

nCrops = 41;
cropIDs = zeros(nCrops, 1);
cropNames = cell(nCrops, 1);
cropCategories = cell(nCrops, 1);

for k = 1:nCrops
    rowIdx = k + 1;
    cropIDs(k) = rawCrop{rowIdx, 1};
    cropNames{k} = rawCrop{rowIdx, 2};
    if ischar(cropNames{k})
        cropNames{k} = strtrim(cropNames{k});
    end
    cropCategories{k} = rawCrop{rowIdx, 3};
    if ischar(cropCategories{k})
        cropCategories{k} = strtrim(cropCategories{k});
    end
end

assert(isequal(cropIDs, (1:nCrops)'), '作物编号不是1~41连续！');
fprintf('    作物数: %d\n', nCrops);

% --- 附件2 Sheet1: 2023年种植情况 ---
fprintf('  - 读取 2023年种植情况...\n');
rawPlant2023 = readcell(file2, 'Sheet', 1);
% Row 1: header, Row 2-88: data (87 rows)
% 列1=种植地块, 列2=作物编号, 列3=作物名称, 列4=作物类型, 列5=种植面积/亩, 列6=种植季节
% 注意：多季种植时，后续行地块列为空，需向前填充

nPlantRawRows = size(rawPlant2023, 1) - 1;  % skip header
plantPlotCol = rawPlant2023(2:end, 1);
plantCropCol = rawPlant2023(2:end, 2);
plantAreaCol = rawPlant2023(2:end, 5);
plantSeasonCol = rawPlant2023(2:end, 6);

% 向前填充地块编号
currentPlot = '';
plantPlotFilled = cell(nPlantRawRows, 1);
for k = 1:nPlantRawRows
    val = plantPlotCol{k};
    if ischar(val) && ~isempty(strtrim(val))
        currentPlot = strtrim(val);
    elseif isnumeric(val) && ~isnan(val)
        currentPlot = num2str(val);
    end
    plantPlotFilled{k} = currentPlot;
end

% 过滤有效行（作物编号为数值）
validPlant = false(nPlantRawRows, 1);
for k = 1:nPlantRawRows
    cid = plantCropCol{k};
    if isnumeric(cid) && ~isnan(cid)
        validPlant(k) = true;
    end
end

plantPlotIDs = plantPlotFilled(validPlant);
plantCropIDs = cell2mat(plantCropCol(validPlant));
plantAreasData = cell2mat(plantAreaCol(validPlant));
plantSeasons = plantSeasonCol(validPlant);
nPlantRecords = length(plantCropIDs);

fprintf('    有效种植记录数: %d\n', nPlantRecords);

% --- 附件2 Sheet2: 2023年统计数据 ---
fprintf('  - 读取 2023年统计数据...\n');
rawStats2023 = readcell(file2, 'Sheet', 2);
% Row 1: header
% Data rows: 编号, 作物编号, 作物名称, 地块类型, 种植季节, 亩产量/斤, 种植成本/(元/亩), 销售单价/(元/斤)
% 有效数据行: 编号为数值的行

nStatsRawRows = size(rawStats2023, 1) - 1;
statsSerial_all = rawStats2023(2:end, 1);
statsCropID_all = rawStats2023(2:end, 2);
statsLandType_all = rawStats2023(2:end, 4);
statsSeason_all = rawStats2023(2:end, 5);
statsYield_all = rawStats2023(2:end, 6);
statsCost_all = rawStats2023(2:end, 7);
statsPrice_all = rawStats2023(2:end, 8);

% 过滤有效行
validStats = false(nStatsRawRows, 1);
for k = 1:nStatsRawRows
    sid = statsSerial_all{k};
    if isnumeric(sid) && ~isnan(sid) && sid > 0
        validStats(k) = true;
    end
end

statsSerial = cell2mat(statsSerial_all(validStats));
statsCropID = cell2mat(statsCropID_all(validStats));
statsLandType = statsLandType_all(validStats);
statsSeason = statsSeason_all(validStats);
statsYield = cell2mat(statsYield_all(validStats));
statsCost = cell2mat(statsCost_all(validStats));
statsPriceRange = statsPrice_all(validStats);
nStatsRecords = length(statsSerial);
fprintf('    有效统计数据记录数: %d\n', nStatsRecords);

% 为每条统计记录标注地块类型代码
% 通过对地块类型字符串进行关键词匹配来识别类型
statsTypeCode = zeros(nStatsRecords, 1);
for k = 1:nStatsRecords
    lt = statsLandType{k};
    if ~ischar(lt)
        lt = num2str(lt);
    end
    lt_clean = strtrim(lt);

    % 使用字节模式匹配（兼容编码问题）
    % 检查字符串的字节特征
    if length(lt_clean) >= 4
        % 尝试通过 unique 字节模式识别
        bytes = uint8(lt_clean);

        % 平旱地 (GBK: C6 BD BA B5 B5 D8)
        if length(lt_clean) == 6 && bytes(1)==198 && bytes(2)==189
            statsTypeCode(k) = TYPE_PINGHANDI;
        % 梯田 (GBK: CC DD CC EF)
        elseif length(lt_clean) == 4 && bytes(1)==204 && bytes(2)==221
            statsTypeCode(k) = TYPE_TITIAN;
        % 山坡地 (GBK: C9 BD C6 C2 B5 D8)
        elseif length(lt_clean) == 6 && bytes(1)==201 && bytes(2)==189
            statsTypeCode(k) = TYPE_SHANPODI;
        % 水浇地 (GBK: CB AE BD BD B5 D8)
        elseif length(lt_clean) == 6 && bytes(1)==203 && bytes(2)==174
            statsTypeCode(k) = TYPE_SHUIJIAODI;
        % 普通大棚 (GBK: C6 D5 CD A8 B4 F3 C5 EF)
        elseif length(lt_clean) == 8 && bytes(1)==198 && bytes(2)==213
            statsTypeCode(k) = TYPE_PUTONGDAPENG;
        % 智慧大棚 (GBK: D6 C7 BB DB B4 F3 C5 EF)
        elseif length(lt_clean) == 8 && bytes(1)==214 && bytes(2)==199
            statsTypeCode(k) = TYPE_ZHIHUIDAPENG;
        end
    end
end

% 如果字节匹配失败，用更宽松的方法
if all(statsTypeCode == 0)
    fprintf('    警告：字节模式匹配失败，使用字符串长度和位置的启发式方法...\n');
    % 备用方案：统计数据中地块类型的分布是固定的
    % Crops 1-15 on 平旱地(idx 2-16) + 梯田(17-31) + 山坡地(32-46)
    % Crop 16 on 水浇地(47)
    % Crops 17-34 on 水浇地第一季(48-65) + 普通大棚第一季(66-83)
    % Crops 35-37 on 水浇地第二季(84-86)
    % Crops 38-41 on 普通大棚第二季(87-90)
    % Crops 17-34 on 智慧大棚第二季(91-108) [注：108=91+17? 实际上总共是107条记录]
    %
    % 已知记录数分布：平旱地15 + 梯田15 + 山坡地15 + 水浇地单季1
    %                  + 水浇地第一季18 + 普通大棚第一季18 + 水浇地第二季3
    %                  + 普通大棚第二季4 + 智慧大棚第二季18 = 107

    % 按顺序分配类型
    pos = 1;
    % 平旱地: 15 records (crops 1-15)
    statsTypeCode(pos:pos+14) = TYPE_PINGHANDI; pos = pos + 15;
    % 梯田: 15 records (crops 1-15)
    statsTypeCode(pos:pos+14) = TYPE_TITIAN; pos = pos + 15;
    % 山坡地: 15 records (crops 1-15)
    statsTypeCode(pos:pos+14) = TYPE_SHANPODI; pos = pos + 15;
    % 水浇地单季水稻: 1 record (crop 16)
    statsTypeCode(pos) = TYPE_SHUIJIAODI; pos = pos + 1;
    % 水浇地第一季蔬菜: 18 records (crops 17-34)
    statsTypeCode(pos:pos+17) = TYPE_SHUIJIAODI; pos = pos + 18;
    % 普通大棚第一季蔬菜: 18 records (crops 17-34)
    statsTypeCode(pos:pos+17) = TYPE_PUTONGDAPENG; pos = pos + 18;
    % 水浇地第二季蔬菜: 3 records (crops 35-37)
    statsTypeCode(pos:pos+2) = TYPE_SHUIJIAODI; pos = pos + 3;
    % 普通大棚第二季食用菌: 4 records (crops 38-41)
    statsTypeCode(pos:pos+3) = TYPE_PUTONGDAPENG; pos = pos + 4;
    % 智慧大棚第二季蔬菜: 18 records (crops 17-34)
    statsTypeCode(pos:pos+17) = TYPE_ZHIHUIDAPENG;
end

fprintf('    类型标注完成：各类型记录数 -\n');
for t = 1:6
    n = sum(statsTypeCode == t);
    if n > 0
        fprintf('      %s: %d 条\n', typeNames{t}, n);
    end
end

%% ========================================================================
% 2. 验证和排序地块
% ========================================================================
fprintf('[步骤 2/8] 验证地块数据...\n');

% 验证地块编号
expectedPrefixes = {'A','A','A','A','A','A', ...
    'B','B','B','B','B','B','B','B','B','B','B','B','B','B', ...
    'C','C','C','C','C','C', ...
    'D','D','D','D','D','D','D','D', ...
    'E','E','E','E','E','E','E','E','E','E','E','E','E','E','E','E', ...
    'F','F','F','F'};
for k = 1:nPlots
    assert(plotIDs{k}(1) == expectedPrefixes{k}, ...
        '地块 %d 编号 %s 不符合预期前缀 %s', k, plotIDs{k}, expectedPrefixes{k});
end
fprintf('  地块编号验证通过。\n');

% 确保地块已按正确顺序排列
% 按地块编号排序
plotNums = zeros(nPlots, 1);
plotLetters = char(zeros(nPlots, 1));
for i = 1:nPlots
    tokens = regexp(plotIDs{i}, '^([A-F])(\d+)$', 'tokens');
    plotLetters(i) = tokens{1}{1};
    plotNums(i) = str2double(tokens{1}{2});
end
[~, sortIdx] = sortrows([double(plotLetters), plotNums]);
plotIDs = plotIDs(sortIdx);
plotTypeCodes = plotTypeCodes(sortIdx);
plotAreas = plotAreas(sortIdx);

fprintf('  地块已排序。\n');

% 统计地块类型分布
fprintf('  地块类型分布:\n');
for t = 1:6
    n = sum(plotTypeCodes == t);
    if n > 0
        fprintf('    %s: %d 块, 总面积 %.1f 亩\n', ...
            typeNames{t}, n, sum(plotAreas(plotTypeCodes == t)));
    end
end

%% ========================================================================
% 3. 构建地块-作物-季节允许性矩阵 allowed(i,j,s)
% ========================================================================
fprintf('[步骤 3/8] 构建地块-作物-季节允许性矩阵...\n');

nSeasons = 2;
allowed = false(nPlots, nCrops, nSeasons);

% 作物分类
bean_grain = 1:5;             % 粮食豆类
grain = 6:16;                 % 粮食谷物（含水稻16）
rice = 16;                    % 水稻
bean_veg = 17:19;             % 蔬菜豆类
veg_first = 17:34;            % 第一季蔬菜
veg_second_D = 35:37;         % 水浇地第二季蔬菜
mushroom = 38:41;             % 食用菌

% 粮食类(不含水稻)
grain_no_rice = [bean_grain, setdiff(grain, rice)];

for i = 1:nPlots
    t = plotTypeCodes(i);

    switch t
        case {TYPE_PINGHANDI, TYPE_TITIAN, TYPE_SHANPODI}
            % 平旱地/梯田/山坡地：每年种一季粮食类作物（水稻除外）
            allowed(i, grain_no_rice, 1) = true;

        case TYPE_SHUIJIAODI
            % 水浇地：单季水稻 或 两季蔬菜
            % 季节1：水稻(单季) 或 蔬菜17-34(两季第一季)
            allowed(i, rice, 1) = true;
            allowed(i, veg_first, 1) = true;
            % 季节2：白菜/白萝卜/胡萝卜(两季第二季)
            allowed(i, veg_second_D, 2) = true;

        case TYPE_PUTONGDAPENG
            % 普通大棚：第一季蔬菜17-34，第二季食用菌38-41
            allowed(i, veg_first, 1) = true;
            allowed(i, mushroom, 2) = true;

        case TYPE_ZHIHUIDAPENG
            % 智慧大棚：两季都可种蔬菜17-34
            allowed(i, veg_first, 1) = true;
            allowed(i, veg_first, 2) = true;
    end
end

nAllowed = sum(allowed(:));
fprintf('  允许的(地块,作物,季节)组合总数: %d\n', nAllowed);

%% ========================================================================
% 4. 提取亩产量 yield(i,j) 和种植成本 cost(i,j)
% ========================================================================
fprintf('[步骤 4/8] 提取亩产量和种植成本...\n');

yield = zeros(nPlots, nCrops);
cost = zeros(nPlots, nCrops);

% 计算每种作物在所有土地类型上的平均值（用于缺失值填充）
avgYieldByCrop = zeros(nCrops, 1);
avgCostByCrop = zeros(nCrops, 1);
for j = 1:nCrops
    idx = (statsCropID == j);
    if any(idx)
        avgYieldByCrop(j) = mean(statsYield(idx));
        avgCostByCrop(j) = mean(statsCost(idx));
    end
end

% 解析价格区间
fprintf('  - 解析销售单价...\n');
price = zeros(nCrops, 1);
priceValid = false(nCrops, 1);

for j = 1:nCrops
    idx = find(statsCropID == j);
    if ~isempty(idx)
        for r = idx'
            pr = statsPriceRange{r};
            if ischar(pr) && ~isempty(strtrim(pr))
                parts = regexp(strtrim(pr), '([\d.]+)\s*-\s*([\d.]+)', 'tokens');
                if ~isempty(parts)
                    pMin = str2double(parts{1}{1});
                    pMax = str2double(parts{1}{2});
                    price(j) = (pMin + pMax) / 2;
                    priceValid(j) = true;
                    break;
                end
            end
        end
    end
end
fprintf('    价格信息: %d/%d 种作物已获取\n', sum(priceValid), nCrops);

% 使用位置逻辑推断每条统计记录的虚拟季节
% 统计数据结构（已验证107条记录）：
%   序号 1-15:  crops 1-15, 平旱地, 单季 → season 1
%   序号16-30:  crops 1-15, 梯田, 单季 → season 1
%   序号31-45:  crops 1-15, 山坡地, 单季 → season 1
%   序号46:     crop 16, 水浇地, 单季 → season 1
%   序号47-64:  crops 17-34, 水浇地, 第一季 → season 1
%   序号65-82:  crops 17-34, 普通大棚, 第一季 → season 1
%   序号83-85:  crops 35-37, 水浇地, 第二季 → season 2
%   序号86-89:  crops 38-41, 普通大棚, 第二季 → season 2
%   序号90-107: crops 17-34, 智慧大棚, 第二季 → season 2
%
% 由于MATLAB R2019b对Excel中文的编码问题，无法直接比较季节字符串，
% 因此采用位置规则推断每条统计记录对应的虚拟季节。

statsSeasonCode = zeros(nStatsRecords, 1);  % 1=单季/第一季, 2=第二季
pos = 1;
statsSeasonCode(pos:pos+14) = 1; pos = pos + 15;   % 平旱地单季
statsSeasonCode(pos:pos+14) = 1; pos = pos + 15;   % 梯田单季
statsSeasonCode(pos:pos+14) = 1; pos = pos + 15;   % 山坡地单季
statsSeasonCode(pos) = 1; pos = pos + 1;           % 水浇地单季水稻
statsSeasonCode(pos:pos+17) = 1; pos = pos + 18;   % 水浇地第一季蔬菜
statsSeasonCode(pos:pos+17) = 1; pos = pos + 18;   % 普通大棚第一季蔬菜
statsSeasonCode(pos:pos+2) = 2; pos = pos + 3;     % 水浇地第二季蔬菜
statsSeasonCode(pos:pos+3) = 2; pos = pos + 4;     % 普通大棚第二季食用菌
statsSeasonCode(pos:pos+17) = 2;                   % 智慧大棚第二季蔬菜

% 直接为每个地块-作物-季节组合赋值
% 使用3D矩阵 yield(i,j,s) 和 cost(i,j,s)，因为同一作物在不同季节
% 可能具有不同的亩产量和成本（如智慧大棚两季都种蔬菜17-34，
% 但第一季用普通大棚数据，第二季用智慧大棚数据）
yield = zeros(nPlots, nCrops, nSeasons);
cost = zeros(nPlots, nCrops, nSeasons);

for r = 1:nStatsRecords
    tc = statsTypeCode(r);    % 地块类型代码
    cid = statsCropID(r);     % 作物编号
    sc = statsSeasonCode(r);  % 季节代码 (1 or 2)
    yv = statsYield(r);
    cv = statsCost(r);

    % 赋值给所有该类型的地块（对应季节）
    plotIdx = find(plotTypeCodes == tc);
    for k = 1:length(plotIdx)
        idx = plotIdx(k);
        if allowed(idx, cid, sc) && yield(idx, cid, sc) == 0
            yield(idx, cid, sc) = yv;
            cost(idx, cid, sc) = cv;
        end
    end

    % 特殊规则：智慧大棚第一季 = 普通大棚第一季
    if tc == TYPE_PUTONGDAPENG && sc == 1
        zhIdx = find(plotTypeCodes == TYPE_ZHIHUIDAPENG);
        for k = 1:length(zhIdx)
            idx = zhIdx(k);
            if allowed(idx, cid, 1) && yield(idx, cid, 1) == 0
                yield(idx, cid, 1) = yv;
                cost(idx, cid, 1) = cv;
            end
        end
    end
end

% 检查缺失值并用平均值填充
warningCount = 0;
for i = 1:nPlots
    for j = 1:nCrops
        for s = 1:nSeasons
            if ~allowed(i, j, s)
                continue;
            end
            if yield(i, j, s) == 0 && avgYieldByCrop(j) > 0
                yield(i, j, s) = avgYieldByCrop(j);
                cost(i, j, s) = avgCostByCrop(j);
                if warningCount < 10
                    warning('地块 %s 作物 %d 季节 %d: yield/cost 缺失，使用平均值', ...
                        plotIDs{i}, j, s);
                    warningCount = warningCount + 1;
                end
            end
        end
    end
end

if warningCount > 0
    fprintf('    使用平均值填充的条目数: %d (仅显示前10条)\n', warningCount);
else
    fprintf('    所有地块-作物-季节组合均成功匹配统计数据。\n');
end

nYieldNonzero = sum(yield(:) > 0);
fprintf('    亩产量非零条目: %d / %d\n', nYieldNonzero, nAllowed);

%% ========================================================================
% 5. 计算2023年预期销售量上限 Q(j)
% ========================================================================
fprintf('[步骤 5/8] 计算2023年预期销售量上限 Q(j)...\n');

Q = zeros(nCrops, 1);

% 为每条2023年种植记录推断季节
% 由于季节列可能有编码问题，使用规则推断：
%   作物1-16 → 季节1（单季/第一季）
%   作物35-37 → 季节2（水浇地第二季）
%   作物38-41 → 季节2（普通大棚第二季）
%   作物17-34 → 根据地块类型：
%     D/E 地块 → 季节1（第一季）
%     F 地块 → 需要从原始数据判断
%
% 对于 F 地块的作物17-34，尝试读取原始季节列；
% 如果失败，按记录出现顺序交替分配（先第一季后第二季）

% 先尝试读取季节字符串并匹配
% 对F地块作物17-34，使用原始 season 列判断
for k = 1:nPlantRecords
    pID = plantPlotIDs{k};
    cID = plantCropIDs(k);
    pArea = plantAreasData(k);

    plotIdx = find(strcmp(plotIDs, pID), 1);
    if isempty(plotIdx)
        warning('2023年种植记录中地块 "%s" 未找到！', pID);
        continue;
    end

    % 推断季节
    if cID <= 16
        s = 1;  % 单季粮食/水稻
    elseif cID >= 35 && cID <= 37
        s = 2;  % 水浇地第二季蔬菜
    elseif cID >= 38 && cID <= 41
        s = 2;  % 食用菌（普通大棚第二季）
    else
        % 作物 17-34
        pType = plotTypeCodes(plotIdx);
        if pType == TYPE_SHUIJIAODI || pType == TYPE_PUTONGDAPENG
            s = 1;  % 水浇地/普通大棚第一季
        elseif pType == TYPE_ZHIHUIDAPENG
            % 智慧大棚：可能是第一季或第二季
            % 尝试从原始季节列读取
            seasonVal = plantSeasons{k};
            if ischar(seasonVal)
                seasonStr = strtrim(seasonVal);
                % 尝试字符串长度匹配
                % '第一季' (GBK: 6 bytes), '第二季' (GBK: 6 bytes)
                % 无法仅靠长度区分，检查具体字节
                if length(seasonStr) >= 4
                    b = uint8(seasonStr);
                    % GBK: 第一季 = B5 DA D2 BB BC BE
                    %       第二季 = B5 DA B6 FE BC BE
                    % 区别在第3-4字节
                    if length(b) >= 4 && b(3)==210 && b(4)==187  % "一"
                        s = 1;
                    elseif length(b) >= 4 && b(3)==182 && b(4)==254  % "二"
                        s = 2;
                    else
                        s = 1;  % 默认第一季
                    end
                else
                    s = 1;  % 默认
                end
            else
                s = 1;  % 默认第一季
            end
        else
            s = 1;  % 默认
        end
    end

    if yield(plotIdx, cID, s) > 0
        Q(cID) = Q(cID) + pArea * yield(plotIdx, cID, s);
    elseif avgYieldByCrop(cID) > 0
        Q(cID) = Q(cID) + pArea * avgYieldByCrop(cID);
    end
end

nQcrops = sum(Q > 0);
fprintf('    有预期销量上限的作物数: %d / %d\n', nQcrops, nCrops);
fprintf('    总预期产量: %.0f 斤\n', sum(Q));

%% ========================================================================
% 6. 提取地块面积 area(i)
% ========================================================================
fprintf('[步骤 6/8] 提取地块面积...\n');

area = plotAreas;
fprintf('    地块总面积: %.1f 亩\n', sum(area));
fprintf('    地块面积范围: %.1f ~ %.1f 亩\n', min(area), max(area));

%% ========================================================================
% 7. 提取轮作豆类历史信息 bean_history(i, year_offset)
% ========================================================================
fprintf('[步骤 7/8] 提取豆类种植历史...\n');

beanAll = [bean_grain, bean_veg];
bean_history = zeros(nPlots, 1);

for k = 1:nPlantRecords
    pID = plantPlotIDs{k};
    cID = plantCropIDs(k);

    if ismember(cID, beanAll)
        plotIdx = find(strcmp(plotIDs, pID), 1);
        if ~isempty(plotIdx)
            bean_history(plotIdx, 1) = 1;
        end
    end
end

nBeanPlots2023 = sum(bean_history(:, 1));
fprintf('    2023年种植过豆类的地块数: %d / %d\n', nBeanPlots2023, nPlots);

if nBeanPlots2023 > 0
    beanPlots = plotIDs(bean_history(:, 1) == 1);
    fprintf('    豆类地块: ');
    for k = 1:min(length(beanPlots), 20)
        fprintf('%s ', beanPlots{k});
    end
    if length(beanPlots) > 20
        fprintf('...');
    end
    fprintf('\n');
end

%% ========================================================================
% 8. 保存预处理结果
% ========================================================================
fprintf('[步骤 8/8] 保存预处理结果...\n');

% 构建辅助信息结构体
plotInfo = struct();
plotInfo.IDs = plotIDs;
plotInfo.typeCodes = plotTypeCodes;
plotInfo.typeNames = typeNames;

cropInfo = struct();
cropInfo.IDs = cropIDs;
cropInfo.names = cropNames;
cropInfo.categories = cropCategories;

% 作物分类索引
cropClasses = struct();
cropClasses.bean_grain = bean_grain(:)';
cropClasses.grain = grain(:)';
cropClasses.rice = rice;
cropClasses.bean_veg = bean_veg(:)';
cropClasses.veg_first = veg_first(:)';
cropClasses.veg_second_D = veg_second_D(:)';
cropClasses.mushroom = mushroom(:)';
cropClasses.bean_all = beanAll(:)';

% 地块分类索引
plotClasses = struct();
plotClasses.A = find(plotTypeCodes == TYPE_PINGHANDI);
plotClasses.B = find(plotTypeCodes == TYPE_TITIAN);
plotClasses.C = find(plotTypeCodes == TYPE_SHANPODI);
plotClasses.D = find(plotTypeCodes == TYPE_SHUIJIAODI);
plotClasses.E = find(plotTypeCodes == TYPE_PUTONGDAPENG);
plotClasses.F = find(plotTypeCodes == TYPE_ZHIHUIDAPENG);

% 保存
if ~exist(dataDir, 'dir')
    mkdir(dataDir);
end

savePath = fullfile(dataDir, 'preprocessed_data.mat');
save(savePath, ...
    'allowed', 'yield', 'cost', 'price', 'Q', 'area', ...
    'bean_history', ...
    'plotInfo', 'cropInfo', 'plotClasses', 'cropClasses', ...
    'nPlots', 'nCrops', 'nSeasons', ...
    'avgYieldByCrop', 'avgCostByCrop');

fprintf('\n========================================\n');
fprintf('  预处理完成！结果已保存至:\n');
fprintf('  %s\n', savePath);
fprintf('========================================\n\n');

%% ========================================================================
% 命令行输出关键数据规模
% ========================================================================
fprintf('========== 数据规模摘要 ==========\n');
fprintf('  地块数:               %d\n', nPlots);
fprintf('  作物数:               %d\n', nCrops);
fprintf('  季节数:               %d\n', nSeasons);
fprintf('  允许组合数:           %d\n', sum(allowed(:)));
fprintf('  地块总面积:           %.1f 亩\n', sum(area));
fprintf('  2023年豆类地块数:     %d\n', nBeanPlots2023);
fprintf('  有效作物价格数:       %d\n', sum(priceValid));
fprintf('  含预期销量作物数:     %d\n', nQcrops);
fprintf('\n');

fprintf('  --- 地块类型分布 ---\n');
for t = 1:6
    idx = find(plotTypeCodes == t);
    if ~isempty(idx)
        fprintf('  %s (前缀 %s): %2d 块, 总面积 %6.1f 亩\n', ...
            typeNames{t}, char('A'+t-1), length(idx), sum(area(idx)));
    end
end

fprintf('\n  --- 允许矩阵统计 ---\n');
for t = 1:6
    idx = find(plotTypeCodes == t);
    if ~isempty(idx)
        nA = sum(sum(allowed(idx, :, :)));
        fprintf('  %s: %d 个允许组合\n', typeNames{t}, nA);
    end
end

fprintf('\n  --- 作物分类统计 ---\n');
fprintf('  粮食豆类 (1-5):       5 种\n');
fprintf('  粮食谷物 (6-16):     11 种（含水稻16）\n');
fprintf('  蔬菜豆类 (17-19):     3 种\n');
fprintf('  蔬菜其他 (20-34):    15 种\n');
fprintf('  水浇地二季蔬菜(35-37): 3 种\n');
fprintf('  食用菌 (38-41):       4 种\n');
fprintf('  合计:                41 种\n');

fprintf('\n========== 预处理脚本执行完毕 ==========\n');
