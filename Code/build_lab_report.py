#!/usr/bin/env python
# -*- coding: utf-8 -*-
"""
基于期末大作业模板，生成实验报告。保留原模板所有格式、表格、合并单元格。
"""

import os, copy
from docx import Document
from docx.shared import Pt, Cm, Emu
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.oxml.ns import qn

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TEMPLATE = os.path.join(ROOT, 'docs', '期末大作业.docx')
OUTPUT = os.path.join(ROOT, 'docs', '实验报告.docx')
RESULT_DIR = os.path.join(ROOT, 'Result')

def fill_table(doc):
    """填写封面表格中的学生信息"""
    t = doc.tables[0]
    # R3: 实验人员 - 年级 (C2)
    t.rows[3].cells[2].text = '2024级'
    # R4: 实验人员 - 专业 (C2)
    t.rows[4].cells[2].text = '信息与计算科学'
    # R5: 实验人员 - 学号 (C2)
    t.rows[5].cells[2].text = '24111302044'
    # R6: 实验人员 - 姓名 (C2)
    t.rows[6].cells[2].text = '尹文静'
    # R7: 实验日期
    t.rows[7].cells[1].text = '2026年6月'
    # R8: 上交日期
    t.rows[8].cells[1].text = '2026年6月6日'

def set_run_font(run, font_name='宋体', size=Pt(12), bold=False):
    """设置run的字体"""
    run.font.name = font_name
    run._element.rPr.rFonts.set(qn('w:eastAsia'), font_name)
    if size: run.font.size = size
    run.bold = bold

def replace_paragraph_text(para, new_text, font_name='宋体', size=Pt(12), bold=False):
    """替换段落文本，保留格式"""
    for run in para.runs:
        run.text = ''
    if para.runs:
        para.runs[0].text = new_text
        set_run_font(para.runs[0], font_name, size, bold)
    else:
        r = para.add_run(new_text)
        set_run_font(r, font_name, size, bold)

def append_content_paragraph(doc, text, font_name='宋体', size=Pt(12), bold=False, align=None, indent=True):
    """在文档末尾添加内容段落"""
    # 在"五、小结"段落前插入
    ref_idx = None
    for i, p in enumerate(doc.paragraphs):
        if '五、小结' in p.text or '五、小' in p.text:
            ref_idx = i
            break

    if ref_idx is None:
        ref_idx = len(doc.paragraphs) - 1

    # 在ref_idx之前插入
    ref_element = doc.paragraphs[ref_idx]._element
    new_p = copy.deepcopy(doc.paragraphs[ref_idx]._element)
    # Clear and set text
    for r in new_p.findall(qn('w:r')):
        new_p.remove(r)
    r_elem = copy.deepcopy(doc.paragraphs[ref_idx].runs[0]._element) if doc.paragraphs[ref_idx].runs else None
    if r_elem is not None:
        new_r = copy.deepcopy(r_elem)
        for t in new_r.findall(qn('w:t')):
            t.text = text
        new_p.append(new_r)

    ref_element.addprevious(new_p)

def main():
    doc = Document(TEMPLATE)

    # 填写封面信息
    fill_table(doc)

    # ---- 重写各章节内容 ----
    # 直接在原段落上替换文本（保留格式），在章节之间插入新段落

    # 获取所有段落引用
    paras = doc.paragraphs

    # 替换各节标题后的内容段落
    # P0-P4: 封面
    # P5: 一、实验目的
    # P6: 实验目的内容
    # P7: 二、实验环境
    # P8: 实验环境内容
    # P9-P21: 三、实验内容
    # P22-P23: 四、实验设计
    # P25-P28: 五、小结

    # --- 一、实验目的 (P6) ---
    replace_paragraph_text(paras[6],
        '本实验旨在针对北方某山村农作物种植策略优化问题，运用数学建模方法建立混合整数线性规划(MILP)模型，'
        '并利用MATLAB工具进行求解。具体目标包括：(1)基于2023年实际种植数据，在确定性条件下优化2024-2030年种植方案，'
        '比较超额产量滞销浪费与半价出售两种情景的经济效益差异；(2)引入亩产量、种植成本、销售价格的不确定性变化趋势，'
        '分析时变参数对最优种植策略的影响；(3)通过随机模拟方法，考虑农作物之间的替代性、互补性和参数相关性，'
        '评估种植方案在不确定环境中的稳健性。通过本次实验，掌握复杂约束条件下MILP模型的建模技巧、YALMIP建模语言的'
        '使用方法，以及灵敏度分析和随机模拟在决策支持中的应用。',
        size=Pt(12))

    # --- 二、实验环境 (P8) ---
    replace_paragraph_text(paras[8],
        '硬件环境：Intel Core i7处理器，16GB RAM，Windows 11操作系统。'
        '软件环境：MATLAB R2019b (含Optimization Toolbox 8.4)，YALMIP 20250626工具箱，'
        'intlinprog混合整数线性规划求解器，Microsoft Excel 2019。'
        '编程语言：MATLAB（数据预处理与模型求解），Python 3.13（文档生成与图表后处理）。',
        size=Pt(12))

    # --- 三、实验内容 (P10-P21 共12段) ---
    # 将P10替换为详细的问题描述
    content_sections = [
        # P10: 背景概述
        ('P10', '研究区域为黄河以北某山村，地处温带季风气候区，受地形和纬度影响，山区温度偏低，'
         '无霜期较短，露天耕地每年仅能完成一个完整的种植季。全村耕地总面积为1201亩，分散于34个'
         '大小不同的露天耕地地块中，按地形与灌溉条件分为平旱地（A1-A6，365亩）、梯田（B1-B14，619亩）、'
         '山坡地（C1-C6，108亩）和水浇地（D1-D8，109亩）四种类型。此外，村内还建有16个普通大棚'
         '（E1-E16，各0.6亩）和4个智慧大棚（F1-F4，各0.6亩），共计54个独立种植单元。涉及41种农作物，'
         '涵盖粮食豆类（1-5号）、粮食谷物（6-16号，含水稻16号）、蔬菜豆类（17-19号）、蔬菜其他（20-37号）'
         '和食用菌（38-41号）五大类别。数据来源于该村2023年的实际种植统计。'),
        # P11: 种植规则
        ('P11', '各地块类型具有差异化的种植规则：(1)平旱地、梯田和山坡地每年仅可种植一季粮食类作物'
         '（水稻除外），允许种植的作物编号范围为1-15；(2)水浇地具有两种可选种植模式——单季水稻模式'
         '（全年仅种水稻，编号16）和双季蔬菜模式（第一季可选17-34号蔬菜，第二季仅限白菜35号、白萝卜36号、'
         '胡萝卜37号），两种模式通过二元变量实现互斥选择；(3)普通大棚每年种植两季，第一季必须从17-34号蔬菜中选择，'
         '第二季必须种植38-41号食用菌中的一种；(4)智慧大棚环境可控，两季均可自由选择17-34号蔬菜品种。'),
        # P12: 约束条件
        ('P12', '除土地类型差异化规则外，模型需满足以下通用约束：第一，最小种植面积约束——每季每块地的'
         '种植面积不得小于0.1亩，以防止过度分散化种植，该约束通过引入二元指示变量y_{ijs}^{(t)}实现线性化：'
         '0.1·y_{ijs}^{(t)} ≤ x_{ijs}^{(t)} ≤ A_i·y_{ijs}^{(t)}。第二，轮作豆类约束——自2023年起，每块耕地'
         '每连续三年间隔内至少需种植一次豆类作物（1-5号或17-19号），以维持土壤氮素平衡和减少病虫害。'
         '第三，预期销售量上限——每种作物的年度销售量以2023年该作物全村总产量计算值Q_j为上限，'
         '超出部分在问题1情景(1)中直接浪费（价值为零），在情景(2)中以原价50%折价出售。'),
        # P13-P14: 问题1
        ('P13', '【问题1：确定性优化】假设各农作物的亩产量、种植成本和销售价格在未来各年保持2023年水平不变。'
         '每年种植的农作物当季销售，超出预期销售量上限的产量按两种情景处理：情景(1)中滞销浪费，不能出售；'
         '情景(2)中按2023年销售价格的50%降价出售。要求分别给出2024-2030年共7年的最优种植方案。'),
        ('P14', '【问题2：不确定性优化】在问题1基础上，引入多种不确定性因素的逐年变化趋势。具体而言：'
         '小麦和玉米的亩产量以每年5%-10%的速率增长（建模时取中值7.5%）；其他作物亩产量相对2023年'
         '在±5%范围内波动（期望为零，确定性模型中不做趋势调整）；所有作物种植成本平均每年增加5%；'
         '粮食类作物销售价格基本稳定；蔬菜类销售价格平均每年增长5%；食用菌类销售价格呈下降趋势，'
         '其中木耳每年下降5%，其他食用菌每年下降1%-5%（取中值3%）。要求综合考虑上述趋势，给出2024-2030年的最优种植方案。'),
        # P15-P16: 问题3
        ('P15', '【问题3：拓展分析】在问题2的参数趋势基础上，进一步考虑农作物之间的替代性和互补性，'
         '以及预期产量、销售价格和种植成本之间的相关性。替代性指的是功能相似的作物（如同类谷物、同类蔬菜）'
         '在市场上可相互替代，其价格变化呈负相关关系；互补性指的是某些作物轮作可改善土壤结构，'
         '应在约束中鼓励搭配种植。相关性包括：同一作物产量与价格之间的负相关（丰产导致价格下降）、'
         '产量与成本之间的弱正相关（高产往往需要更多投入）等。'),
        ('P16', '问题3采用随机模拟方法求解。设定S=20个随机情景，每个情景中通过多元正态分布和Cholesky分解'
         '生成具有相关结构的参数扰动，叠加到问题2的确定性趋势上。具体参数设置：替代组内价格相关系数'
         'ρ_sub=-0.3；亩产量波动标准差σ_y=5%；成本波动标准差σ_c=2.5%；粮食价格波动标准差σ_pg=2%；'
         '蔬菜和食用菌价格波动标准差σ_pv=5%。对每个情景分别求解MILP模型，统计20个情景的利润分布'
         '和平均种植方案，并与问题2的确定性结果进行对比分析。'),
    ]

    # Map to actual paragraph indices
    para_map = {10: 'P10', 11: 'P11', 12: 'P12', 13: 'P13',
                14: 'P14', 15: 'P15', 16: 'P16'}

    for item in content_sections:
        p_key, text = item
        p_idx = int(p_key[1:])
        if p_idx < len(paras):
            replace_paragraph_text(paras[p_idx], text, size=Pt(12))

    # --- 四、实验设计 (P22-P23) ---
    replace_paragraph_text(paras[22],
        '四、实验设计（含模型建立、求解推导、关键代码说明）', size=Pt(12), bold=True)

    design_text = (
        '一、符号体系与变量定义。令I={1,...,54}为地块编号集合，J={1,...,41}为作物编号集合，'
        'S={1,2}为季节集合，T={1,...,7}为年份集合(2024-2030)。核心决策变量：x_{ijs}^{(t)}≥0为种植面积(亩)，'
        'y_{ijs}^{(t)}∈{0,1}为二元种植指示变量，u_i^{(t)}∈{0,1}为水浇地模式选择(1=水稻,0=蔬菜)，'
        'z_j^{(t)}≥0为超额产量(斤)。参数：A_i为地块面积，Y_{ijs}^{(t)}为亩产量(斤/亩)，'
        'C_{ijs}^{(t)}为种植成本(元/亩)，P_j^{(t)}为销售单价(元/斤)，Q_j为预期销售量上限(斤)，'
        'H_i为2023年豆类种植历史标志。详细符号表见参赛论文。'
        '\n\n'
        '二、目标函数。总利润Π=Σ_{t=1}^{7}[R^{(t)}-C_{total}^{(t)}]，其中销售收入R^{(t)}=Σ_j P_j^{(t)}[Q_{total,j}^{(t)}-(1-α)z_j^{(t)}]，'
        'α=0时超额废弃(情景1)，α=0.5时半价出售(情景2)。总产量Q_{total,j}^{(t)}=Σ_i Σ_s Y_{ijs}^{(t)} x_{ijs}^{(t)}。'
        '总成本C_{total}^{(t)}=Σ_{i,j,s} C_{ijs}^{(t)} x_{ijs}^{(t)}。'
        '\n\n'
        '三、约束条件。(1)土地利用约束：旱地单季总面积=A_i，水浇地两季各=A_i并通过大M法实现水稻/蔬菜模式互斥，'
        '大棚固定作物类型和面积。(2)最小面积：0.1y≤x≤A_i·y。(3)轮作豆类：每三年窗口内Σy_bean≥1。'
        '(4)超额产量：z_j^{(t)}≥Q_{total,j}^{(t)}-Q_j。(5)问题2参数趋势：小麦玉米亩产年增7.5%，成本年增5%，'
        '蔬菜价年增5%，木耳价年降5%，其他菌年降3%。问题3叠加相关随机扰动。'
        '\n\n'
        '四、求解算法。采用MATLAB R2019b+YALMIP 20250626+intlinprog求解。模型规模：每年约2173变量(1062连续+1062二元'
        '+8模式+41超额)，7年共约15211变量，约束9074条。求解参数：MaxTime=600s，RelativeGapTolerance=2%。'
        '所有算例均在根节点获得全局最优解，单个情景求解时间约10-40秒。使用model_builder.m函数统一建模，'
        '通过参数化实现问题1/2/3的递进求解。'
    )
    replace_paragraph_text(paras[23], design_text, size=Pt(11))

    # --- 五、小结 (P25-P28) ---
    replace_paragraph_text(paras[25], '五、小结（尹文静 24111302044）', size=Pt(12), bold=True)

    summary_text = (
        '通过本次数学建模期末大作业，我完成了从数据预处理、模型建立、算法实现到结果分析的完整建模流程，'
        '收获如下：\n\n'
        '（1）掌握了混合整数线性规划(MILP)在实际农业优化问题中的建模方法。特别是轮作豆类约束的线性化、'
        '水浇地模式选择的大M法实现、以及超额产量的分段线性处理等技巧，这些在课堂理论学习中难以深入体会，'
        '通过亲手编码求解才有了深刻理解。\n\n'
        '（2）学会了YALMIP优化建模语言的使用。YALMIP的声明式语法大大简化了复杂约束的表达，'
        '特别是与intlinprog的接口调用非常便捷。同时也认识到大规模MILP模型的求解效率高度依赖模型结构——'
        '本文的块对角结构（各年独立+轮作耦合）使得分支定界算法能够高效剪枝，所有算例均在根节点收敛。\n\n'
        '（3）理解了不确定性分析的层次递进：问题1的确定性基准→问题2的趋势外推→问题3的随机模拟，'
        '三个层次逐步增加现实性。随机模拟揭示的"分散化效应"（确定性专业化→不确定性多元化）'
        '深刻体现了投资组合理论在农业决策中的应用。\n\n'
        '（4）遇到的困难包括：MATLAB R2019b对Excel中文编码的兼容性问题（通过地块编号前缀识别和统计数据结构'
        '位置推断解决）；灵敏度分析中min_area=1.0时模型不可行（因大棚面积仅0.6亩，无法满足最小面积约束）；'
        '以及Python生成Word文档时的样式兼容性处理。这些问题的解决过程锻炼了工程化编程和调试能力。\n\n'
        '（5）本次大作业的不足之处：模型未考虑需求弹性（Q_j固定）、极端气候风险、劳动力约束等现实因素，'
        '未来可在随机规划框架下引入更丰富的场景生成机制和风险度量（如CVaR），使模型更加贴近实际。'
    )
    replace_paragraph_text(paras[26], summary_text, size=Pt(11))

    # 清除多余段落
    for i in [27, 28]:
        if i < len(paras):
            replace_paragraph_text(paras[i], '', size=Pt(12))

    # P17-P21 (问题2/3描述段) 已在上面的content_sections中处理
    # 清除未处理的段落
    for i in [17, 18, 19, 20, 21]:
        if i < len(paras) and paras[i].text.strip():
            replace_paragraph_text(paras[i], '', size=Pt(12))

    # 保存
    doc.save(OUTPUT)
    print(f'实验报告已保存: {OUTPUT}')

if __name__ == '__main__':
    main()
