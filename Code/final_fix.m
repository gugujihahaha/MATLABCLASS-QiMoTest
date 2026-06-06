%% Generate remaining figures and fix everything
addpath(genpath('Code/YALMIP-master')); addpath('Code');
load('Data/preprocessed_data.mat');
load('Result/result2.mat');
set(0,'DefaultAxesFontName','SimHei'); set(0,'DefaultTextFontName','SimHei');
T=7; yearLabels=2024:2030;

%% Fig10: category profit
catNames={'粮食豆类(1-5)','粮食谷物(6-16)','蔬菜豆类(17-19)','蔬菜(20-34)','二季菜(35-37)','食用菌(38-41)'};
catRanges={1:5,6:16,17:19,20:34,35:37,38:41};
catProfit=zeros(6,T);
for c=1:6
    for t=1:T
        cm=cropMatrix{t};
        cr=catRanges{c};
        for jj=1:length(cr)
            j=cr(jj);
            for i=1:54
                if cm(i,j)>0.001
                    yld=yield(i,j,1)*(1+0.075*double(j==6||j==7))^(t-1);
                    prc=price(j);
                    if j>=17&&j<=37,prc=prc*(1+0.05)^(t-1);end
                    if j==41,prc=prc*(1-0.05)^(t-1);
                    elseif j>=38&&j<=40,prc=prc*(1-0.03)^(t-1);end
                    cst=cost(i,j,1)*(1+0.05)^(t-1);
                    catProfit(c,t)=catProfit(c,t)+cm(i,j)*(yld*prc-cst);
                end
            end
        end
    end
end
figure('Position',[50 50 900 500],'Color','w','Visible','off');
area(yearLabels,catProfit'/1e4,'LineWidth',0.5);
set(gca,'FontName','SimHei','FontSize',11);
xlabel('年份','FontName','SimHei','FontSize',12);
ylabel('利润贡献(万元)','FontName','SimHei','FontSize',12);
title('图10: 各作物大类利润贡献变化趋势(问题2)','FontName','SimHei','FontSize',13);
legend(catNames,'Location','eastoutside','FontName','SimHei','FontSize',8);
grid on; box on;
saveas(gcf,'Result/fig10_category_profit.png'); close;
fprintf('Fig10 regenerated.\n');

%% Check existing figs
d=dir('Result/fig*.png');
fprintf('Total figures: %d\n',length(d));
for k=1:length(d)
    fprintf('  %s  %d bytes  %s\n',d(k).name,d(k).bytes,d(k).date);
end
