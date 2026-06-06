function gen_fig10()
    yalmip('clear');
    load('Data/preprocessed_data.mat');
    load('Result/result2.mat');
    T = 7;
    yearLabels = 2024:2030;

    catNames = {'豆类(1-5)','谷物(6-16)','蔬豆(17-19)','蔬菜(20-34)','二季菜(35-37)','食用菌(38-41)'};
    catRanges = {1:5, 6:16, 17:19, 20:34, 35:37, 38:41};
    catProfit = zeros(6, T);

    for c = 1:6
        crops = catRanges{c};
        for t = 1:T
            cm = cropMatrix{t};
            for jj = 1:length(crops)
                j = crops(jj);
                for i = 1:54
                    if cm(i, j) > 0.001
                        yld = yield(i, j, 1) * (1 + 0.075 * double(j == 6 || j == 7))^(t-1);
                        prc = price(j);
                        if j >= 17 && j <= 37
                            prc = prc * (1 + 0.05)^(t-1);
                        end
                        if j == 41
                            prc = prc * (1 - 0.05)^(t-1);
                        elseif j >= 38 && j <= 40
                            prc = prc * (1 - 0.03)^(t-1);
                        end
                        cst = cost(i, j, 1) * (1 + 0.05)^(t-1);
                        catProfit(c, t) = catProfit(c, t) + cm(i, j) * (yld * prc - cst);
                    end
                end
            end
        end
    end

    figure('Position', [100, 100, 900, 500], 'Color', 'w');
    area(yearLabels, catProfit' / 1e4, 'LineWidth', 0.5);
    set(gca, 'FontSize', 11);
    xlabel('年份', 'FontSize', 12);
    ylabel('利润贡献（万元）', 'FontSize', 12);
    title('各作物大类利润贡献变化趋势（问题2）', 'FontSize', 13, 'FontWeight', 'bold');
    legend(catNames, 'Location', 'eastoutside', 'FontSize', 8);
    grid on;
    box on;
    saveas(gcf, 'Result/fig10_category_profit.png');
    close;
    fprintf('Figure 10 generated successfully.\n');
end
