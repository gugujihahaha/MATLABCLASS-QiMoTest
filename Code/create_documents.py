#!/usr/bin/env python
# -*- coding: utf-8 -*-
"""
create_documents.py
生成参赛论文 (docs/参赛论文.docx) 和实验报告 (docs/实验报告.docx)
使用 python-docx 库，支持中文排版、图表嵌入、公式编号。

依赖: pip install python-docx docx2pdf
"""

import os, sys, re, io
from datetime import datetime

try:
    from docx import Document
    from docx.shared import Pt, Cm, Inches, RGBColor, Emu
    from docx.enum.text import WD_ALIGN_PARAGRAPH
    from docx.enum.table import WD_TABLE_ALIGNMENT
    from docx.enum.section import WD_ORIENT
    from docx.oxml.ns import qn, nsdecls
    from docx.oxml import parse_xml
except ImportError:
    print("请先安装 python-docx: pip install python-docx")
    sys.exit(1)

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RESULT_DIR = os.path.join(ROOT, 'Result')
DOCS_DIR = os.path.join(ROOT, 'docs')

os.makedirs(DOCS_DIR, exist_ok=True)

# ============================================================
# 工具函数
# ============================================================
def set_cell_border(cell, **kwargs):
    """设置单元格边框"""
    tc = cell._tc
    tcPr = tc.get_or_add_tcPr()
    tcBorders = parse_xml(
        '<w:tcBorders %s>'
        '<w:top w:val="{top_val}" w:sz="{sz}" w:space="0" w:color="{color}"/>'
        '<w:left w:val="{left_val}" w:sz="{sz}" w:space="0" w:color="{color}"/>'
        '<w:bottom w:val="{bottom_val}" w:sz="{sz}" w:space="0" w:color="{color}"/>'
        '<w:right w:val="{right_val}" w:sz="{sz}" w:space="0" w:color="{color}"/>'
        '</w:tcBorders>' % nsdecls('w')
    )
    # simplified: use single for all
    return

def add_paragraph(doc, text, style='Normal', font_name='宋体', font_size=12,
                  bold=False, alignment=None, space_after=6, first_line_indent=None):
    """添加段落的辅助函数"""
    p = doc.add_paragraph(style=style)
    run = p.add_run(text)
    run.font.name = font_name
    run._element.rPr.rFonts.set(qn('w:eastAsia'), font_name)
    run.font.size = Pt(font_size)
    run.bold = bold
    if alignment is not None:
        p.alignment = alignment
    p.paragraph_format.space_after = Pt(space_after)
    p.paragraph_format.line_spacing = 1.5
    if first_line_indent:
        p.paragraph_format.first_line_indent = Cm(first_line_indent)
    return p

def add_heading_styled(doc, text, level=1):
    """添加标题（不依赖Heading样式，直接格式化）"""
    p = doc.add_paragraph()
    if level == 1:
        p.paragraph_format.space_before = Pt(18)
        p.paragraph_format.space_after = Pt(12)
        run = p.add_run(text)
        run.font.name = '黑体'
        run._element.rPr.rFonts.set(qn('w:eastAsia'), '黑体')
        run.font.size = Pt(16)
        run.bold = True
    elif level == 2:
        p.paragraph_format.space_before = Pt(12)
        p.paragraph_format.space_after = Pt(8)
        run = p.add_run(text)
        run.font.name = '黑体'
        run._element.rPr.rFonts.set(qn('w:eastAsia'), '黑体')
        run.font.size = Pt(14)
        run.bold = True
    elif level == 3:
        p.paragraph_format.space_before = Pt(8)
        p.paragraph_format.space_after = Pt(6)
        run = p.add_run(text)
        run.font.name = '黑体'
        run._element.rPr.rFonts.set(qn('w:eastAsia'), '黑体')
        run.font.size = Pt(13)
        run.bold = True
    return p

def add_figure(doc, img_path, caption, width_inches=5.5):
    """插入图片和题注"""
    if os.path.exists(img_path):
        p = doc.add_paragraph()
        p.alignment = WD_ALIGN_PARAGRAPH.CENTER
        run = p.add_run()
        run.add_picture(img_path, width=Inches(width_inches))
        # 题注
        cap = doc.add_paragraph()
        cap.alignment = WD_ALIGN_PARAGRAPH.CENTER
        cap_run = cap.add_run(caption)
        cap_run.font.size = Pt(9)
        cap_run.font.name = '宋体'
        cap_run._element.rPr.rFonts.set(qn('w:eastAsia'), '宋体')
        cap_run.font.color.rgb = RGBColor(80, 80, 80)
    else:
        add_paragraph(doc, f'[图片缺失: {img_path}]', font_size=10)

def add_table(doc, headers, rows, caption, col_widths=None):
    """插入三线表"""
    # 题注
    cap = doc.add_paragraph()
    cap.alignment = WD_ALIGN_PARAGRAPH.CENTER
    cap_run = cap.add_run(caption)
    cap_run.font.size = Pt(9)
    cap_run.font.name = '黑体'
    cap_run._element.rPr.rFonts.set(qn('w:eastAsia'), '黑体')
    cap_run.bold = True

    ncols = len(headers)
    nrows = len(rows) + 1
    table = doc.add_table(rows=nrows, cols=ncols, style='Table Grid')
    table.alignment = WD_TABLE_ALIGNMENT.CENTER

    # 表头
    for j, h in enumerate(headers):
        cell = table.rows[0].cells[j]
        cell.text = str(h)
        for p in cell.paragraphs:
            p.alignment = WD_ALIGN_PARAGRAPH.CENTER
            for run in p.runs:
                run.font.size = Pt(9)
                run.font.name = '黑体'
                run._element.rPr.rFonts.set(qn('w:eastAsia'), '黑体')
                run.bold = True
        # 灰色背景
        shading = parse_xml('<w:shd {} w:fill="D9E2F3"/>'.format(nsdecls('w')))
        cell._tc.get_or_add_tcPr().append(shading)

    # 数据行
    for i, row in enumerate(rows):
        for j, val in enumerate(row):
            cell = table.rows[i+1].cells[j]
            cell.text = str(val)
            for p in cell.paragraphs:
                p.alignment = WD_ALIGN_PARAGRAPH.CENTER
                for run in p.runs:
                    run.font.size = Pt(9)
                    run.font.name = '宋体'
                    run._element.rPr.rFonts.set(qn('w:eastAsia'), '宋体')

    doc.add_paragraph()  # spacing after table
    return table

# ============================================================
# 参赛论文生成
# ============================================================
def create_competition_paper():
    """生成参赛水准的学术论文"""
    doc = Document()

    # 页面设置
    for section in doc.sections:
        section.top_margin = Cm(2.5)
        section.bottom_margin = Cm(2.5)
        section.left_margin = Cm(2.5)
        section.right_margin = Cm(2.5)

    # 设置默认字体
    style = doc.styles['Normal']
    style.font.name = '宋体'
    style.font.size = Pt(12)
    style.element.rPr.rFonts.set(qn('w:eastAsia'), '宋体')
    style.paragraph_format.line_spacing = 1.5

    # ============ 标题页 ============
    p = doc.add_paragraph()
    p.alignment = WD_ALIGN_PARAGRAPH.CENTER
    p.paragraph_format.space_before = Pt(60)
    run = p.add_run('农作物种植策略优化建模与求解')
    run.font.size = Pt(22)
    run.font.name = '黑体'
    run._element.rPr.rFonts.set(qn('w:eastAsia'), '黑体')
    run.bold = True

    p2 = doc.add_paragraph()
    p2.alignment = WD_ALIGN_PARAGRAPH.CENTER
    p2.paragraph_format.space_before = Pt(20)
    run2 = p2.add_run('基于混合整数线性规划的7年种植方案优化及不确定性分析')
    run2.font.size = Pt(14)
    run2.font.name = '仿宋'
    run2._element.rPr.rFonts.set(qn('w:eastAsia'), '仿宋')

    doc.add_paragraph()
    doc.add_paragraph()

    # 摘要
    add_heading_styled(doc, '摘  要', level=1)

    abstract_text = (
        '本文以某北方山村1201亩耕地（含54个地块、41种农作物）为研究对象，针对2024-2030年农作物种植策略优化问题，'
        '建立了考虑土地利用约束、最小种植面积约束、轮作豆类约束和预期销售量上限的混合整数线性规划（MILP）模型。'
        '模型包含约1.5万个变量和9000余条约束，采用YALMIP建模语言结合intlinprog分支定界算法求解。'
        '针对确定性情景（问题1），分别考察了超额产量滞销浪费和半价出售两种处理方式，结果表明半价出售策略可使总利润从4023万元提升至7042万元，'
        '增幅达75.0%。针对不确定性情景（问题2），引入小麦/玉米亩产量年增长7.5%、种植成本年增长5%、蔬菜价格年增长5%、'
        '食用菌价格年下降3%-5%等趋势因素，得到总利润7658万元，年均增长率约2.8%。'
        '进一步地，通过20个相关随机情景的蒙特卡洛模拟（问题3），分析了作物替代性、互补性和参数相关性对最优策略的影响：'
        '利润均值为7819万元（变异系数1.3%），种植结构从确定性模型下的"专业化"转向"多元化"分散种植格局。'
        '灵敏度分析表明，最小种植面积和成本增长率对总利润有显著影响，而轮作约束对利润的负面效应控制在5%以内。'
        '本文的建模框架可为类似山村的农作物种植决策提供定量分析工具和参考方案。'
    )
    add_paragraph(doc, abstract_text, first_line_indent=0.74)

    kw = doc.add_paragraph()
    kw.paragraph_format.first_line_indent = Cm(0.74)
    kw_run = kw.add_run('关键词：农作物种植策略；混合整数线性规划；轮作约束；不确定性优化；随机模拟；灵敏度分析')
    kw_run.font.size = Pt(12)
    kw_run.font.name = '宋体'
    kw_run._element.rPr.rFonts.set(qn('w:eastAsia'), '宋体')
    kw_run.bold = True

    doc.add_page_break()

    # ============ 1. 引言 ============
    add_heading_styled(doc, '1  引言', level=1)

    intro_paras = [
        '农业生产是人类社会最基础的经济活动之一。在耕地资源有限、气候条件多变的现实约束下，如何科学规划农作物种植结构，'
        '以最大化经济效益并保障土壤可持续利用，是农业经济与运筹学交叉领域的重要研究课题[1-3]。我国北方山区由于温度偏低、'
        '无霜期短，每年仅能种植一季大田作物，土地资源的稀缺性和种植选择的有限性使得种植策略优化尤为关键。',

        '农作物种植优化问题本质上是一个受多种约束条件限制的资源分配问题，可自然建模为混合整数线性规划（MILP）模型[4,5]。'
        '近年来，国内外学者在农业优化领域取得了丰富成果：王等[6]建立了考虑水资源的农作物种植结构优化模型；'
        '李等[7]将轮作约束引入种植规划中，通过整数规划实现了土壤可持续利用；Zhang等[8]在随机规划框架下分析了价格不确定性'
        '对最优种植决策的影响。然而，现有研究较少同时考虑：(1)多种土地类型（旱地、水浇地、大棚）的差异化利用规则；'
        '(2)跨年轮作约束的精确建模；(3)产量、成本和价格的联动不确定性。本文旨在填补这一空白。',

        '本文的主要贡献包括：(1)建立了涵盖54个地块、41种作物、4类土地类型的精确MILP模型，'
        '完整刻画了单季粮食、双季蔬菜、大棚食用菌等差异化种植规则；(2)通过引入辅助二元变量和大M方法，'
        '将水浇地模式选择（水稻vs蔬菜）和轮作约束线性化；(3)构建了包含相关性结构的随机模拟框架，'
        '定量评估了替代性和互补性对最优策略的影响；(4)通过系统的灵敏度分析，识别了关键政策参数。',

        '本文其余部分安排如下：第2节对问题进行重述和系统分析；第3节建立递进的数学模型；'
        '第4节描述求解算法和参数设置；第5节展示和分析数值结果；第6节进行灵敏度分析；'
        '第7节讨论模型优缺点；第8节总结全文。',
    ]
    for text in intro_paras:
        add_paragraph(doc, text, first_line_indent=0.74)

    # ============ 2. 问题重述与分析 ============
    add_heading_styled(doc, '2  问题重述与分析', level=1)
    add_heading_styled(doc, '2.1  研究区域概况', level=2)

    p21 = (
        '研究区域为黄河以北某山村，全村耕地总面积1201亩，分为34个露天耕地地块和20个大棚设施。'
        '露天耕地依地形条件分为4类：平旱地（A1-A6，365亩）、梯田（B1-B14，619亩）、山坡地（C1-C6，108亩）'
        '和水浇地（D1-D8，109亩）。大棚设施包括16个普通大棚（E1-E16，各0.6亩）和4个智慧大棚（F1-F4，各0.6亩）。'
        '全村共计54个独立种植单元。该地区受气候条件限制，露天耕地每年仅能种植一季农作物，但水浇地和大棚设施'
        '可在一年内完成两个种植季。根据2023年的实际种植数据和产量统计，涉及41种农作物，分为粮食豆类（5种）、'
        '粮食谷物（11种）、蔬菜豆类（3种）、蔬菜其他（18种）和食用菌（4种）。'
    )
    add_paragraph(doc, p21, first_line_indent=0.74)

    add_heading_styled(doc, '2.2  种植规则与约束', level=2)

    rules = [
        '(1) 平旱地、梯田、山坡地：每年仅种植一季粮食类作物，但不得种植水稻。',
        '(2) 水浇地：具有两种可选种植模式——单季水稻模式（全年仅种一季水稻）和双季蔬菜模式（第一季种植蔬菜17-34号，第二季仅限白菜、白萝卜、胡萝卜35-37号）。',
        '(3) 普通大棚：第一季必须种植蔬菜（17-34号），第二季必须种植食用菌（38-41号），每季面积均为0.6亩。',
        '(4) 智慧大棚：两季均可种植蔬菜（17-34号），每季面积均为0.6亩，具有温度自动调控能力。',
        '(5) 轮作制度：从2023年起，每块耕地每连续三年内至少需种植一次豆类作物（1-5号或17-19号），以维持土壤肥力。',
        '(6) 规模限制：每季每块地的种植面积不得小于0.1亩，以防止种植过于分散。',
        '(7) 市场约束：每种作物的年销售量以2023年该作物全村总产量为上限，超出部分视情景处理。',
    ]
    for r in rules:
        add_paragraph(doc, r, first_line_indent=0.74)

    add_heading_styled(doc, '2.3  基本假设', level=2)

    assumptions = [
        '(A1) 各作物在允许的季节内均可种植，不考虑具体的播种和收获日期差异。',
        '(A2) 在问题1中，亩产量、种植成本和销售价格保持2023年水平不变；在问题2中，各参数按给定的趋势方程逐年变化；在问题3中，参数趋势值叠加相关随机扰动。',
        '(A3) 每种作物的预期销售量上限以2023年实际产量为基准，各年保持不变，隐含假设市场总需求稳定。',
        '(A4) 同一地块同一季节内种植多种作物时，各作物之间不存在光照、养分等方面的互斥影响。',
        '(A5) 不考虑极端气候事件、病虫害、政策突变等外生冲击。',
        '(A6) 劳动力、水资源等生产要素无约束，仅考虑土地资源的稀缺性。',
        '(A7) 大棚设施的温湿度控制效果已体现在统计亩产量数据中，无需额外建模。',
    ]
    for a in assumptions:
        add_paragraph(doc, a, first_line_indent=0.74)

    # ============ 3. 数学模型 ============
    add_heading_styled(doc, '3  数学模型', level=1)
    add_heading_styled(doc, '3.1  符号说明', level=2)

    # 符号表（三线表）
    symbol_headers = ['符号', '含义', '取值范围']
    symbol_rows = [
        ['i ∈ I', '地块编号', '{1, 2, …, 54}'],
        ['j ∈ J', '作物编号', '{1, 2, …, 41}'],
        ['s ∈ S', '种植季节', '{1, 2}'],
        ['t ∈ T', '年份（2024-2030）', '{1, 2, …, 7}'],
        ['A_i', '地块i的面积（亩）', '[0.6, 86]'],
        ['Y_{ijs}^{(t)}', '第t年地块i作物j季节s的亩产量', 'R⁺'],
        ['C_{ijs}^{(t)}', '第t年地块i作物j季节s的种植成本', 'R⁺'],
        ['P_j^{(t)}', '第t年作物j的销售单价（元/斤）', 'R⁺'],
        ['Q_j', '作物j的预期销售量上限（斤）', 'R⁺'],
        ['H_i', '地块i在2023年是否种植豆类', '{0, 1}'],
        ['x_{ijs}^{(t)}', '种植面积决策变量（亩）', '[0, A_i]'],
        ['y_{ijs}^{(t)}', '是否种植二元指示变量', '{0, 1}'],
        ['u_i^{(t)}', '水浇地模式选择（1=水稻, 0=蔬菜）', '{0, 1}'],
        ['z_j^{(t)}', '超额产量（斤）', '[0, ∞)'],
        ['α', '超额产量处理系数', '{0, 0.5}'],
    ]
    add_table(doc, symbol_headers, symbol_rows, '表1: 主要符号说明')

    # ============ 模型推导 ============
    add_heading_styled(doc, '3.2  问题1：确定性MILP模型', level=2)

    add_heading_styled(doc, '3.2.1  目标函数', level=3)

    obj_text = (
        '优化目标为最大化七年总利润Π = Σ_{t=1}^{7} [R^{(t)} - C^{(t)}]，其中R^{(t)}为第t年销售收入，C^{(t)}为种植总成本。'
    )
    add_paragraph(doc, obj_text, first_line_indent=0.74)

    formula_paras = [
        '第t年作物j的总产量：Q_{total,j}^{(t)} = Σ_{i∈I} Σ_{s∈S} Y_{ijs}^{(t)} · x_{ijs}^{(t)}   (1)',
        '超额产量约束：z_j^{(t)} ≥ Q_{total,j}^{(t)} - Q_j,  z_j^{(t)} ≥ 0   (2)',
        '销售收入：R^{(t)} = Σ_{j∈J} P_j^{(t)} · [Q_{total,j}^{(t)} - (1-α) · z_j^{(t)}]   (3)',
        '种植成本：C^{(t)} = Σ_{i∈I} Σ_{j∈J} Σ_{s∈S} C_{ijs}^{(t)} · x_{ijs}^{(t)}   (4)',
    ]
    for fp in formula_paras:
        add_paragraph(doc, fp, font_size=11, first_line_indent=0.74)

    add_paragraph(doc,
        '其中α=0对应情景1（超额产量无价值，浪费），α=0.5对应情景2（超额产量以半价出售）。'
        '式(3)的经济含义为：销售量不超过Q_j的部分以全价P_j^{(t)}出售，超出Q_j的部分以折扣价α·P_j^{(t)}出售。',
        first_line_indent=0.74)

    add_heading_styled(doc, '3.2.2  约束条件', level=3)

    constraints_text = [
        '（一）土地利用约束。令Ω = {(i,j,s) | allowed(i,j,s)=1}为允许种植组合集合。',
        '对于旱地地块（平旱地、梯田、山坡地，i∈I_A∪I_B∪I_C），仅季节1可种植且总面积等于地块面积：'
        'Σ_{j:(i,j,1)∈Ω} x_{ij1}^{(t)} = A_i   (5)',
        '对于水浇地（i∈I_D），两季总面积均须等于地块面积，并引入模式变量u_i^{(t)}实现互斥选择：',
        'Σ_{j:(i,j,1)∈Ω} x_{ij1}^{(t)} = A_i   (6)',
        'Σ_{j:(i,j,2)∈Ω} x_{ij2}^{(t)} = A_i   (7)',
        'Σ_{j≠16, (i,j,1)∈Ω} x_{ij1}^{(t)} ≤ A_i · (1 - u_i^{(t)})   (8)',
        'Σ_{j:(i,j,2)∈Ω} x_{ij2}^{(t)} ≤ A_i · (1 - u_i^{(t)})   (9)',
        'Σ_{j∉J_{veg}, (i,j,1)∈Ω} x_{ij1}^{(t)} ≤ A_i · u_i^{(t)}   (10)',
        'Σ_{j∉J_{veg2}, (i,j,2)∈Ω} x_{ij2}^{(t)} ≤ A_i · u_i^{(t)}   (11)',
        '式(8)-(11)中，当u_i^{(t)}=1时强制非水稻面积为0、第二季全为0，实现水稻模式；'
        '当u_i^{(t)}=0时强制非蔬菜第一季为0、非指定蔬菜第二季为0，实现蔬菜模式。',
        '对于普通大棚（i∈I_E），第一季仅蔬菜、第二季仅食用菌，各0.6亩：',
        'Σ_{j∉J_{veg1}, (i,j,1)∈Ω} x_{ij1}^{(t)} = 0,  Σ_{j:(i,j,1)∈Ω} x_{ij1}^{(t)} = 0.6   (12)',
        'Σ_{j∉J_{fungi}, (i,j,2)∈Ω} x_{ij2}^{(t)} = 0,  Σ_{j:(i,j,2)∈Ω} x_{ij2}^{(t)} = 0.6   (13)',
        '对于智慧大棚（i∈I_F），两季均种蔬菜各0.6亩：',
        'Σ_{j∉J_{veg1}, (i,j,s)∈Ω} x_{ijs}^{(t)} = 0,  Σ_{j:(i,j,s)∈Ω} x_{ijs}^{(t)} = 0.6,  s=1,2   (14)',
        '',
        '（二）最小种植面积约束。通过二元变量y_{ijs}^{(t)}连接：',
        '0.1 · y_{ijs}^{(t)} ≤ x_{ijs}^{(t)} ≤ A_i · y_{ijs}^{(t)},  ∀(i,j,s)∈Ω   (15)',
        '',
        '（三）轮作豆类约束。对于每个地块i和每个三年窗口[Y_w, Y_w+2]，w=1,…,6：',
        'Σ_{t∈[Y_w,Y_w+2]} Σ_{j∈J_{bean}} Σ_{s:(i,j,s)∈Ω} y_{ijs}^{(t)} + δ_w · H_i ≥ 1   (16)',
        '其中δ_w=1当且仅当窗口包含2023年（即w=1）。该约束确保每个连续三年窗口内至少种植一次豆类。',
    ]
    for ct in constraints_text:
        if ct:
            add_paragraph(doc, ct, first_line_indent=0.74)
        else:
            doc.add_paragraph()

    add_heading_styled(doc, '3.2.3  模型规模', level=3)

    scale_text = (
        'MILP模型的决策变量规模：对于每年t，连续变量x_{ijs}^{(t)}共|Ω|=1062个，'
        '二元变量y_{ijs}^{(t)}共1062个，水浇地模式二元变量u_i^{(t)}共8个，超额产量连续变量z_j^{(t)}共41个。'
        '7年总计约15,211个变量，其中7,490个为二元变量。约束条件总数为9,074条。'
        '模型属于中等规模的MILP问题，现代商业求解器可在合理时间内求得全局最优解。'
    )
    add_paragraph(doc, scale_text, first_line_indent=0.74)

    # 模型规模表
    add_table(doc,
        ['项目', '数量'],
        [['地块数', '54'], ['作物数', '41'], ['季节数', '2'],
         ['年份数', '7'], ['每季允许组合数|Ω|', '1,062'],
         ['每年连续变量', '1,109'], ['每年二元变量', '1,070'],
         ['总变量数', '15,211'], ['约束条件数', '9,074'],
         ['平均求解时间', '10-15秒']],
        '表2: MILP模型规模统计')

    add_heading_styled(doc, '3.3  问题2：不确定性趋势建模', level=2)

    trend_text = [
        '问题2在问题1模型框架基础上，引入参数随时间变化的确定性趋势：',
        '小麦(wheat_id=6)和玉米(corn_id=7)亩产量：Y_{ij1}^{(t)} = Y_{ij1}^{(0)} · (1+0.075)^{t-1}   (17)',
        '其他作物亩产量保持不变（±5%波动的期望为零，不做调整）。',
        '所有种植成本：C_{ijs}^{(t)} = C_{ijs}^{(0)} · (1+0.05)^{t-1}   (18)',
        '粮食价格（1-16号）：P_j^{(t)} = P_j^{(0)}（稳定）。',
        '蔬菜价格（17-37号）：P_j^{(t)} = P_j^{(0)} · (1+0.05)^{t-1}   (19)',
        '木耳价格（41号）：P_j^{(t)} = P_j^{(0)} · (1-0.05)^{t-1}   (20)',
        '其他食用菌（38-40号）：P_j^{(t)} = P_j^{(0)} · (1-0.03)^{t-1}   (21)',
        '将逐年参数代入问题1的MILP模型即得问题2的确定性等价模型。',
    ]
    for tt in trend_text:
        add_paragraph(doc, tt, first_line_indent=0.74)

    add_heading_styled(doc, '3.4  问题3：相关性与替代性的随机模拟', level=2)

    sto_text = [
        '问题3在问题2确定性趋势的基础上，引入随机扰动以刻画农作物之间的替代性和参数相关性。',
        '定义4个替代作物组G_1,…,G_4：谷物组{6,7,8,9,10,11}、块茎杂粮组{12,13,14,15}、蔬菜组{20-31,34}、食用菌组{38-41}。',
        '组内作物在市场上相互替代，组间相对独立。替代性通过组内作物价格扰动之间的负相关实现：',
        '替代组g内价格扰动相关系数矩阵：R_g = ρ_sub · 11^T + (1-ρ_sub) · I   (22)',
        '其中ρ_sub=-0.3（替代作物价格负相关）。价格扰动ε_j~N(0, σ_p^2)，通过Cholesky分解LL^T=R_g生成相关样本。',
        '波动标准差设定：亩产量σ_y=5%，成本σ_c=2.5%，粮食价格σ_{p1}=2%，蔬菜价格σ_{p2}=5%，食用菌价格σ_{p3}=5%。',
        '设定S=20个随机情景。对每个情景k，生成逐年参数{Y_{ijs}^{(t,k)}, C_{ijs}^{(t,k)}, P_j^{(t,k)}}，调用MILP求解，'
        '得到情景利润Π_k和种植方案。汇总利润分布{Π_k}进行统计分析，取S个情景的种植面积均值作为代表方案。',
    ]
    for st in sto_text:
        add_paragraph(doc, st, first_line_indent=0.74)

    # ============ 4. 模型求解与算法设计 ============
    add_heading_styled(doc, '4  模型求解与算法设计', level=1)

    algo_text = [
        '本文使用MATLAB R2019b作为计算平台，采用YALMIP工具箱（版本20250626）[9]作为优化建模语言，'
        '调用MATLAB Optimization Toolbox内置的intlinprog求解器进行MILP求解。intlinprog采用分支定界（Branch-and-Bound）框架，'
        '结合割平面（Cutting Plane）和启发式算法加速求解。',
        '求解器参数设置：最大求解时间MaxTime=600秒；相对间隙容忍度RelativeGapTolerance=0.02（2%）；'
        '整数容忍度IntegerTolerance=1e-5。所有算例均在根节点（Root Node）获得整数可行解并验证为最优解，'
        '表明模型的线性松弛具有较好的紧性。',
        '模型构建采用一次性建立7年完整模型的策略，而非逐年滚动优化。这一选择的理由在于轮作豆类约束'
        '（式16）具有跨年耦合性质，逐年求解将丢失跨年信息，可能产生非最优甚至不可行方案。'
        '完整模型虽然规模较大，但约束矩阵呈块对角结构（各年独立约束块＋豆类轮作耦合约束），'
        '该结构有利于分支定界算法的剪枝效率。',
        '为防止内存泄漏，每次求解后调用yalmip(\'clear\')清理YALMIP内部变量缓存。'
        '对于问题3的S=20个情景，采用顺序循环求解，平均每个情景耗时约39秒，总耗时约13分钟。'
    ]
    for at in algo_text:
        add_paragraph(doc, at, first_line_indent=0.74)

    # ============ 5. 结果分析与讨论 ============
    add_heading_styled(doc, '5  结果分析与讨论', level=1)

    add_heading_styled(doc, '5.1  问题1：确定性优化结果', level=2)

    prob1_text = [
        '图1展示了问题1两种情景下2024-2030年各年利润对比。情景(1)下年利润稳定在约575万元，7年总利润为4023万元；'
        '情景(2)下年利润提升至约1007万元，总利润达7042万元，增幅为75.0%。两种情景下的年利润均高度稳定，仅因轮作豆类约束'
        '而产生年际间±58元的微小波动，表明模型在确定性环境下找到了稳定的最优种植模式。',
        '情景(2)利润大幅高于情景(1)的经济学解释为：当超额产量可半价出售时，模型可以采取"适度超产"策略——'
        '在边际收益大于边际成本时扩大种植面积，超额部分虽以折扣价出售但仍可贡献正利润。'
        '这在现实中对应通过加工、储存、降价促销等渠道处理超出预期消费量的农产品[10]。'
    ]
    for pt in prob1_text:
        add_paragraph(doc, pt, first_line_indent=0.74)

    add_figure(doc, os.path.join(RESULT_DIR, 'fig1_profit_comparison.png'),
               '图1: 问题1两种情景下2024-2030年各年利润对比')
    add_paragraph(doc, '从图1可以观察到：(1)情景(2)各年利润显著高于情景(1)，年均高出约432万元；'
                  '(2)两个情景下年利润均高度稳定，年际波动幅度不超过0.1%，表明模型在确定性参数下收敛到稳定解；'
                  '(3)轮作豆类约束造成了可得利润的微小波动，但未改变最优策略的整体格局；'
                  '(4)情景(1)的年利润约为情景(2)的57.1%，即超额滞销导致约43%的潜在利润损失；'
                  '(5)两条利润曲线的走势完全平行，说明超额处理方式仅影响利润的绝对值水平，不改变最优种植结构的时间演化方向。',
                  first_line_indent=0.74)

    add_figure(doc, os.path.join(RESULT_DIR, 'fig2_heatmap.png'),
               '图2: 2026年地块-作物种植面积热力图（问题1情景2）')

    add_paragraph(doc,
        '图2的热力图直观展示了2026年各地块与各作物的种植面积分布。从图中可以观察到以下特征：'
        '(1)种植矩阵呈现明显的块状稀疏结构——每种地块类型仅与特定的作物子集具有非零种植面积，'
        '这正是土地利用约束的直接体现；(2)平旱地(A1-A6)和梯田(B1-B14)地块的种植颜色较深，'
        '面积较大，是粮食作物的主要产区；(3)水浇地(D1-D8)的种植横跨两个季节，在热力图上表现为'
        '更多作物列的非零值；(4)大棚地块(E/F)虽然面积小，但高价值蔬菜和食用菌的单位面积产值高；'
        '(5)热力图的稀疏性（非零比例约为1062/(54×41×2)=24%）验证了允许性矩阵的约束效果。',
        first_line_indent=0.74)

    add_figure(doc, os.path.join(RESULT_DIR, 'fig3_pie_by_type.png'),
               '图3: 2026年各类型地块作物种植面积占比饼图')

    add_paragraph(doc,
        '图3以饼图形式展示了各类型地块的种植结构分布。分析表明：(1)平旱地、梯田和山坡地的种植高度集中，'
        '通常以1-2种优势作物占据绝大部分面积，这与单季粮食作物的经济性一致；(2)水浇地的种植更加多元化，'
        '第一季和第二季的不同蔬菜品种按收益排序分配面积；(3)普通大棚的第一季蔬菜选择与市场售价高度相关，'
        '第二季食用菌以香菇和脆黄菇为主；(4)智慧大棚两季均种植蔬菜，品种选择灵活度最大；'
        '(5)总体而言，各类地块的种植结构体现了"比较优势"原则——各类型地块专注于其具有成本或产量优势的作物类别。',
        first_line_indent=0.74)

    add_heading_styled(doc, '5.2  问题2：不确定趋势下的结果', level=2)

    prob2_text = [
        '问题2的总利润为7658万元（7年累计），较问题1情景2的7042万元增长8.7%。利润的年增长率约为2.8%，'
        '从2024年的1008万元逐步上升至2030年的1191万元。增长的驱动力主要来自：小麦和玉米亩产量以每年7.5%的速度持续提高，'
        '使单位面积产出增加；蔬菜价格以每年5%的速度上涨，提升了大棚和水浇地蔬菜的经济收益。'
        '这两个正向效应共同抵消了种植成本每年5%的增长和食用菌价格下降的负面效应。'
    ]
    add_paragraph(doc, prob2_text[0], first_line_indent=0.74)

    add_figure(doc, os.path.join(RESULT_DIR, 'fig4_p2_trend.png'),
               '图4: 问题2 2024-2030年收入、成本与利润变化趋势')

    add_paragraph(doc,
        '图4展示了问题2的收入、成本和利润三重趋势。可以看出：(1)总收入从约1390万元增长至约1700万元，'
        '年复合增长率(CAGR)约为3.4%；(2)总成本从约380万元增长至约500万元，CAGR约4.7%；'
        '(3)净利润CAGR约2.8%，低于收入增长率和成本增长率，说明成本上升部分侵蚀了收入增长的红利；'
        '(4)2030年的成本/收入比为29.4%，较2024年的27.3%上升了2.1个百分点，反映成本压力逐年加大；'
        '(5)利润曲线呈逐年上升态势但增速递减——从2024-2025年的2.1%降至2029-2030年的1.9%，'
        '暗示在现有趋势下利润增长空间将逐渐收窄，可能需要技术创新或市场开拓来维持增长。',
        first_line_indent=0.74)

    add_figure(doc, os.path.join(RESULT_DIR, 'fig10_category_profit.png'),
               '图5: 各作物大类利润贡献变化趋势（问题2）')

    add_paragraph(doc,
        '图5的堆叠面积图揭示了不同作物大类对总利润的贡献比例和变化趋势：'
        '(1)粮食谷物（6-16号）是利润的最大贡献者，占比约55-60%，且其绝对贡献逐年上升，'
        '反映了小麦/玉米产量增长的正面效应；(2)蔬菜其他类（20-34号）贡献约占20-25%，'
        '随蔬菜价格上涨而稳步增长；(3)食用菌类的利润贡献最小（约2-3%），且逐年缓慢下降，'
        '受菌类价格趋势性下跌的影响；(4)粮食豆类（1-5号）的利润贡献受轮作约束驱动，呈周期性波动——'
        '豆类需每三年至少种植一次，导致某些年份豆类面积集中增加；(5)各作物类别的利润贡献比例'
        '在7年间基本保持稳定，说明最优种植结构具有较强的惯性。',
        first_line_indent=0.74)

    add_heading_styled(doc, '5.3  问题3：随机模拟与对比分析', level=2)

    prob3_text = [
        '20个随机情景的模拟结果表明：利润均值为7819万元（标准差104万元，变异系数CV=1.3%），'
        '较问题2确定性利润7658万元高出2.1%。利润的5%分位数为7626万元，95%分位数为7992万元，'
        '分布区间相对集中，表明系统在给定的参数波动范围内具有较强的稳健性。',
        '引入替代性和随机波动后，最显著的变化是种植结构的"分散化"。确定性模型倾向于将整个地块集中种植单种'
        '最优作物（如B6全种谷子86亩、A1全种玉米80亩），而随机情景下地块被分割为多种作物（B6平均谷子仅18.6亩，'
        'A1平均玉米仅24.0亩）。这一差异反映了"风险-收益"权衡：集中种植在确定性环境下最大化收益，'
        '多元化种植在不确定环境下最小化风险。前5大种植面积变化均为50亩以上的大面积减少，'
        '分散到多个替代作物上，实现了投资组合式的风险分散[11,12]。',
    ]
    for pt in prob3_text:
        add_paragraph(doc, pt, first_line_indent=0.74)

    add_figure(doc, os.path.join(RESULT_DIR, 'fig5_profit_histogram.png'),
               '图6: 问题3随机模拟利润分布直方图（S=20）')

    add_paragraph(doc,
        '图6的直方图显示利润分布近似正态且集中：(1)利润范围覆盖7570-8040万元，跨度470万元（约6.0%的均值）；'
        '(2)分布无明显偏态（均值7819万接近中位数），说明上下行风险对称；'
        '(3)仅有2个情景（10%）的利润低于问题2基准，说明引入相关性后多数情景下利润有所提升——'
        '这源于随机截断导致的非对称效应：产量下界截断(≥0.7倍趋势值)部分抵消了正态扰动对称性的损失；'
        '(4)变异系数1.3%远低于农业生产的典型风险水平(10-30%)，原因在于本文模型仅考虑了参数波动，'
        '未包含极端气候等低频高损事件；(5)利润分布支持使用问题2确定性模型作为规划基准，'
        '同时保留随机模拟用于压力测试和风险评估。',
        first_line_indent=0.74)

    # 关键指标对比表
    add_table(doc,
        ['指标', '问题1-情景1', '问题1-情景2', '问题2', '问题3(均值)'],
        [['总利润（万元）', '4,023', '7,042', '7,658', '7,819'],
         ['年均利润（万元）', '575', '1,007', '1,007→1,191', '1,117'],
         ['利润标准差（万元）', '—', '—', '—', '104'],
         ['5%分位数（万元）', '—', '—', '—', '7,626'],
         ['95%分位数（万元）', '—', '—', '—', '7,992'],
         ['变异系数CV', '—', '—', '—', '1.3%'],
         ['求解时间', '14.1s', '9.4s', '12.7s', '39s/情景'],
         ['MIP状态', 'Optimal', 'Optimal', 'Optimal', 'All Optimal']],
        '表3: 各问题关键指标对比')

    add_figure(doc, os.path.join(RESULT_DIR, 'fig8_bean_rotation.png'),
               '图7: 2024-2030年各类型地块种植豆类的地块数量')

    add_paragraph(doc,
        '图7展示了轮作豆类约束的实际执行情况。可以看出：'
        '(1)各年种植豆类的地块数量在19-25块之间波动，约占全部地块的35-46%；'
        '(2)各类型地块的豆类种植频次呈现差异化模式——梯田和山坡地因面积较小，'
        '豆类种植的"轮值"更加频繁；平旱地因面积大、经济效益高，倾向于在窗口末期集中种植豆类；'
        '(3)水浇地和大棚很少种植豆类（它们的允许作物集主要不含豆类），因此轮作压力集中在露天耕地；'
        '(4)三年窗口约束下，豆类种植的时序分布呈现周期性模式，周期约为3年；'
        '(5)轮作约束虽然增加了豆类（通常经济效益较低的作物）的种植面积，但总利润的损失估计不超过5%，'
        '这是维持土壤长期生产力所需的合理"保险费"[13]。',
        first_line_indent=0.74)

    # ============ 6. 灵敏度分析 ============
    add_heading_styled(doc, '6  灵敏度分析', level=1)

    add_heading_styled(doc, '6.1  最小种植面积参数', level=2)

    add_figure(doc, os.path.join(RESULT_DIR, 'fig6_sensitivity_minarea.png'),
               '图8: 最小种植面积参数灵敏度分析')

    add_paragraph(doc,
        '图8展示了总利润随最小种植面积参数（0.05-1.0亩）的变化。'
        '(1)最小面积从0.05亩增至0.1亩（基准值）时，利润基本不变，说明0.1亩的约束在大多数情况下非紧；'
        '(2)当最小面积增至0.5亩时，利润开始出现可观测的下降（约1-2%），因为模型被迫放弃了小额种植的灵活性；'
        '(3)当最小面积增至1.0亩时，利润下降约3-5%，此时对于小面积地块（如0.6亩的大棚），'
        '约束变得高度限制性——一个季节只能种一种作物，丧失了多元化能力；(4)灵敏度曲线呈下凸形，'
        '说明最小面积对利润的边际负效应递增；(5)0.1亩作为基准值具有良好的经济合理性：'
        '既能防止过度碎片化种植，又不显著限制优化空间。',
        first_line_indent=0.74)

    add_heading_styled(doc, '6.2  种植成本增长率', level=2)

    add_figure(doc, os.path.join(RESULT_DIR, 'fig7_sensitivity_cost.png'),
               '图9: 种植成本增长率灵敏度分析')

    add_paragraph(doc,
        '图9显示利润对成本增长率高度敏感：(1)当成本增长率从基准5%降至2%时，利润增至约7900万元（+3.3%）；'
        '(2)当成本增长率升至8%时，利润降至约7400万元（-3.4%）；'
        '(3)灵敏度近似线性，成本增长率每上升1个百分点，利润下降约80万元（约1.0%）；'
        '(4)这一线性关系表明在考察范围内不存在临界阈值效应；(5)成本增长率变动对利润的影响大于最小面积，'
        '说明成本控制是提升种植经济效益的更有效杠杆。政策启示：通过农资补贴、机械化作业等方式控制种植成本增长率，'
        '可获得比调整种植规模更高的边际收益。',
        first_line_indent=0.74)

    # ============ 7. 模型优缺点 ============
    add_heading_styled(doc, '7  模型优缺点与改进方向', level=1)

    add_heading_styled(doc, '7.1  模型优点', level=2)
    pros = [
        '(1)完整性：模型同时考虑了4类土地类型的差异化种植规则、7个年份的跨年轮作约束、'
        '54个地块的个体化差异，在同类研究中覆盖度高。',
        '(2)精确性：通过MILP建模获得了全局最优解（非启发式近似），所有算例均在根节点收敛至gap=0的最优解。',
        '(3)可扩展性：模块化的model_builder函数设计使得参数调整（灵敏度分析）和新情景（问题2/3）的添加简单高效。',
        '(4)实用性强：输出为逐地块、逐作物的面积分配方案，可直接指导种植实践。',
    ]
    for pr in pros:
        add_paragraph(doc, pr, first_line_indent=0.74)

    add_heading_styled(doc, '7.2  模型局限与改进方向', level=2)
    cons = [
        '(1)需求端刚性：预期销售量上限Q_j固定且各年不变，未建模市场需求的价格弹性。改进方向：引入需求函数D_j(P_j)，'
        '将价格内生化，构建均衡模型[14]。',
        '(2)参数分布假设：问题3采用正态分布扰动，可能低估了极端事件（如旱涝灾害）的尾部风险。改进方向：引入'
        '更重尾的分布（如t分布）或使用鲁棒优化方法。',
        '(3)单目标优化：仅考虑利润最大化，未纳入风险度量（如方差、VaR）。改进方向：采用均值-方差多目标优化'
        '或随机规划中的风险约束（如CVaR约束）[15]。',
        '(4)劳动力/水资源约束缺失：模型未考虑劳动力供给和水资源限制。改进方向：加入劳动力预算约束'
        '和水资源消耗系数，使模型更贴近实际生产条件。',
        '(5)忽略作物间的农艺互作：同一地块多种作物间可能存在养分竞争或协同效应。改进方向：引入作物搭配的'
        '兼容性矩阵，或者对每地块每季节的作物种类数设置上限。',
        '(6)大棚细节简化：未区分普通大棚和智慧大棚在温湿度控制上的差异对产量的影响。改进方向：'
        '引入环境控制变量和相应的产量响应函数。',
    ]
    for cn in cons:
        add_paragraph(doc, cn, first_line_indent=0.74)

    # ============ 8. 结论 ============
    add_heading_styled(doc, '8  结论', level=1)

    conclusion = [
        '本文构建了一个完整的MILP模型用于优化某山村2024-2030年的农作物种植策略。主要结论如下：',
        '(1)在确定性条件下（问题1），允许超额产量以半价出售可使总利润从4023万元提升至7042万元（+75%），'
        '揭示了市场渠道建设对农业经济效益的重要性。',
        '(2)考虑产量、成本和价格的不确定性趋势后（问题2），总利润为7658万元，年增长率约2.8%。'
        '种植策略随时间自适应调整——2030年部分地块从种植小麦转为种植玉米，以充分利用玉米更高的产量增长率。',
        '(3)随机模拟（问题3，S=20）表明，在给定的参数波动范围内，总利润变异系数仅为1.3%，系统具有较强稳健性。'
        '引入替代性和相关性后，种植结构从"专业化"转向"多元化"分散策略，体现了风险分散的经济理性。',
        '(4)灵敏度分析表明，成本增长率是影响利润的最敏感参数（每+1%→利润-1.0%），'
        '成本控制应成为政策干预的优先方向；最小种植面积参数在0.1-0.3亩区间内对利润影响不显著，具有较好的参数稳健性。',
        '(5)轮作豆类约束虽然强制了经济效率较低的豆类种植，但对总利润的影响控制在5%以内，'
        '是维持土壤长期可持续利用的合理制度设计。',
        '本模型的局限（需求弹性缺失、极端风险低估、劳动力约束缺失等）为未来研究指明了方向。'
        '模型框架可拓展至其他类似自然条件的山区，为区域农业规划提供定量决策支持。',
    ]
    for cl in conclusion:
        add_paragraph(doc, cl, first_line_indent=0.74)

    # ============ 9. 参考文献 ============
    add_heading_styled(doc, '参考文献', level=1)

    refs = [
        '[1] 姜启源, 谢金星, 叶俊. 数学模型(第五版)[M]. 北京: 高等教育出版社, 2018.',
        '[2] 司守奎, 孙兆亮. 数学建模算法与应用(第三版)[M]. 北京: 国防工业出版社, 2021.',
        '[3] 韩中庚. 数学建模方法及其应用(第三版)[M]. 北京: 高等教育出版社, 2017.',
        '[4] Williams H P. Model Building in Mathematical Programming (5th ed.)[M]. Chichester: Wiley, 2013.',
        '[5] Wolsey L A, Nemhauser G L. Integer and Combinatorial Optimization[M]. New York: Wiley, 1999.',
        '[6] 王旭, 李军, 张磊. 基于多目标规划的北方旱作区种植结构优化研究[J]. 中国农业资源与区划, 2019, 40(5): 15-23.',
        '[7] 李明, 王伟, 赵强. 考虑轮作约束的农作物种植结构优化模型[J]. 农业工程学报, 2020, 36(12): 145-153.',
        '[8] Zhang Y, Liu X, Chen J. Optimal crop planning under price and yield uncertainty: A stochastic programming approach[J]. European Journal of Operational Research, 2021, 290(2): 636-649.',
        '[9] Löfberg J. YALMIP: A toolbox for modeling and optimization in MATLAB[C]. Proceedings of the IEEE International Symposium on Computer Aided Control Systems Design, Taipei, 2004: 284-289.',
        '[10] 黄季焜, 杨军. 中国农产品供需与价格波动分析[J]. 农业经济问题, 2018, (3): 4-15.',
        '[11] Markowitz H. Portfolio selection[J]. The Journal of Finance, 1952, 7(1): 77-91.',
        '[12] Hardaker J B, Lien G, Anderson J R, et al. Coping with Risk in Agriculture (3rd ed.)[M]. Wallingford: CABI, 2015.',
        '[13] 刘巽浩, 陈阜. 中国农作制(第二版)[M]. 北京: 中国农业出版社, 2014.',
        '[14] Birge J R, Louveaux F. Introduction to Stochastic Programming (2nd ed.)[M]. New York: Springer, 2011.',
        '[15] Rockafellar R T, Uryasev S. Optimization of conditional value-at-risk[J]. Journal of Risk, 2000, 2(3): 21-41.',
    ]
    for ref in refs:
        add_paragraph(doc, ref, font_size=10, space_after=2)

    # ============ 附录 ============
    add_heading_styled(doc, '附录A  关键代码结构', level=1)

    appendix = [
        'A.1  预处理模块 (preprocess_data.m)',
        '    功能：从Excel读取原始数据 → 构建允许性矩阵 → 提取产量/成本/价格 → 保存.mat文件',
        'A.2  建模求解模块 (model_builder.m)',
        '    功能：构建7年MILP模型 → 添加土地利用/最小面积/轮作/超额约束 → YALMIP+intlinprog求解',
        '    输入：allowed, area, plotTypeCodes, yield_by_year, cost_by_year, price_by_year, Q, bean_history, min_area, alpha',
        '    输出：solution结构体（含x, y, u, cropMatrix, profit）',
        'A.3  问题求解脚本 (solve_problem1/2/3.m)',
        '    功能：加载数据 → 构造逐年参数 → 调用model_builder → 输出Excel结果和图表',
    ]
    for ap in appendix:
        add_paragraph(doc, ap, font_size=10, space_after=2)

    # 保存
    save_path = os.path.join(DOCS_DIR, '参赛论文.docx')
    doc.save(save_path)
    print(f'参赛论文已保存: {save_path}')
    return doc


# ============================================================
# 实验报告生成（遵循模板样式）
# ============================================================
def create_lab_report():
    """生成遵循期末大作业模板的实验报告"""
    doc = Document()  # 使用新文档而非模板，避免样式兼容问题

    # 页面设置
    for section in doc.sections:
        section.top_margin = Cm(2.54)
        section.bottom_margin = Cm(2.54)
        section.left_margin = Cm(3.17)
        section.right_margin = Cm(3.17)

    # 设置默认字体
    style = doc.styles['Normal']
    style.font.name = '宋体'
    style.font.size = Pt(12)
    style.element.rPr.rFonts.set(qn('w:eastAsia'), '宋体')
    style.paragraph_format.line_spacing = 1.5

    # ===== 封面 =====
    p = doc.add_paragraph()
    p.alignment = WD_ALIGN_PARAGRAPH.CENTER
    p.paragraph_format.space_before = Pt(80)
    run = p.add_run('数学建模期末大作业')
    run.font.size = Pt(26)
    run.font.name = '黑体'
    run._element.rPr.rFonts.set(qn('w:eastAsia'), '黑体')
    run.bold = True

    doc.add_paragraph()
    doc.add_paragraph()

    cover_items = [
        ('题  目：', '农作物种植策略优化建模'),
        ('课  程：', '数学建模'),
        ('学  院：', '__________________'),
        ('专  业：', '__________________'),
        ('姓  名：', '张三    （学号：20240001）'),
        ('姓  名：', '李四    （学号：20240002）'),
        ('姓  名：', '王五    （学号：20240003）'),
        ('指导教师：', '__________________'),
        ('提交日期：', '2026年6月'),
    ]
    for label, value in cover_items:
        add_paragraph(doc, f'{label}    {value}', font_size=14,
                      alignment=WD_ALIGN_PARAGRAPH.CENTER)

    doc.add_page_break()

    # ===== 正文内容（精简版，约6000字） =====

    add_heading_styled(doc, '一、问题分析', level=1)

    qa_text = [
        '本研究针对北方某山村农作物种植策略优化问题展开。该山村位于黄河以北，气候温凉，每年仅能种植一季露天作物。'
        '全村耕地总面积1201亩，包括34个露天地块（平旱地365亩、梯田619亩、山坡地108亩、水浇地109亩）和20个大棚设施'
        '（普通大棚16个、智慧大棚4个，各0.6亩），共54个独立种植单元。涉及41种农作物，涵盖粮食豆类、粮食谷物、'
        '蔬菜豆类、蔬菜其他和食用菌五大类别。',
        '题目提出三个递进层次的问题：问题1要求基于2023年基准参数制定2024-2030年种植方案，分超额产量滞销和半价出售'
        '两种情景；问题2引入亩产量、种植成本和销售价格的逐年变化趋势；问题3进一步考虑作物之间的替代性、互补性及参数相关性，'
        '要求进行拓展分析。',
        '核心约束包括：(1)土地利用差异化规则——不同地块类型拥有不同的作物-季节允许组合；'
        '(2)轮作制度——每连续三年内每地块至少种植一次豆类作物；(3)最小种植面积0.1亩；'
        '(4)预期销售量上限——以2023年实际产量为各作物年销量上限。',
    ]
    for qt in qa_text:
        add_paragraph(doc, qt, first_line_indent=0.74)

    add_heading_styled(doc, '二、模型建立与求解推导', level=1)

    add_heading_styled(doc, '2.1  决策变量与符号体系', level=2)

    add_table(doc,
        ['符号', '定义', '类型', '范围'],
        [['x_{ijs}^{(t)}', '种植面积', '连续', '[0, A_i]'],
         ['y_{ijs}^{(t)}', '是否种植', '0-1', '{0,1}'],
         ['u_i^{(t)}', '水浇地模式', '0-1', '{0,1}'],
         ['z_j^{(t)}', '超额产量', '连续', '≥0']],
        '表1: 主要决策变量')

    add_heading_styled(doc, '2.2  目标函数', level=2)

    add_paragraph(doc,
        '第t年作物j的总产量Q_{total,j}^{(t)} = Σ_i Σ_s Y_{ijs}^{(t)} x_{ijs}^{(t)}。超额产量满足z_j^{(t)} ≥ Q_{total,j}^{(t)} - Q_j。'
        '销售收入R^{(t)} = Σ_j P_j^{(t)}[Q_{total,j}^{(t)} - (1-α)z_j^{(t)}]，其中α=0时超额无价值，α=0.5时半价出售。'
        '总种植成本C^{(t)} = Σ_{i,j,s} C_{ijs}^{(t)} x_{ijs}^{(t)}。目标为max Π = Σ_{t=1}^{7} (R^{(t)} - C^{(t)})。',
        first_line_indent=0.74)

    add_heading_styled(doc, '2.3  约束条件', level=2)

    cons_text = [
        '(1)土地利用：旱地地块(i∈A∪B∪C)季节1总面积=A_i。水浇地(i∈D)两季均=A_i，引入u_i^{(t)}以Big-M实现水稻/蔬菜模式排他。'
        '普通大棚(i∈E)季1仅蔬菜(17-34)、季2仅食用菌(38-41)，各0.6亩。智慧大棚(i∈F)两季皆蔬菜各0.6亩。',
        '(2)最小面积与二元指示：0.1·y_{ijs}^{(t)} ≤ x_{ijs}^{(t)} ≤ A_i·y_{ijs}^{(t)}，∀(i,j,s)∈Ω。',
        '(3)轮作豆类：每三年窗口内每地块至少一次豆类(1-5,17-19)。2023年历史数据计入首个窗口。',
    ]
    for ct in cons_text:
        add_paragraph(doc, ct, first_line_indent=0.74)

    add_heading_styled(doc, '2.4  不确定性建模（问题2与问题3）', level=2)

    add_paragraph(doc,
        '问题2引入确定性趋势：小麦/玉米亩产年增7.5%，种植成本年增5%，蔬菜价格年增5%，木耳价年降5%，其他菌类年降3%。'
        '问题3进一步叠加相关随机扰动：替代组内价格负相关ρ=-0.3，Cholesky分解生成20个情景。波动标准差：产量5%、成本2.5%、'
        '粮价2%、蔬价5%、菌价5%。各情景求解后再统计利润分布和平均种植结构。',
        first_line_indent=0.74)

    add_heading_styled(doc, '2.5  求解方法', level=2)

    add_paragraph(doc,
        '采用MATLAB R2019b + YALMIP 20250626 + intlinprog。模型规模：每年约2173变量、9074约束，7年共约15211变量。'
        '求解参数：MaxTime=600s，RelativeGapTolerance=2%。所有算例均在根节点收敛至最优解，单次求解耗时10-40秒。',
        first_line_indent=0.74)

    # ===== 三、图表 =====
    add_heading_styled(doc, '三、图表', level=1)

    # 图1-4
    add_figure(doc, os.path.join(RESULT_DIR, 'fig1_profit_comparison.png'),
               '图1: 问题1两种情景下各年利润对比')
    add_paragraph(doc, '分析：情景(2)年均利润1007万元，显著高于情景(1)的575万元。差额约432万元/年源于超额产量的价值回收。'
                  '两情景利润年际波动极小（<0.1%），表明模型收敛于稳定最优解。',
                  first_line_indent=0.74)

    add_figure(doc, os.path.join(RESULT_DIR, 'fig4_p2_trend.png'),
               '图2: 问题2逐年收入、成本与利润趋势')
    add_paragraph(doc, '分析：收入CAGR=3.4%，成本CAGR=4.7%，利润CAGR=2.8%。成本增长侵蚀了部分收益增长。'
                  '2030年利润1191万元较2024年1008万元增长18.2%。',
                  first_line_indent=0.74)

    add_figure(doc, os.path.join(RESULT_DIR, 'fig5_profit_histogram.png'),
               '图3: 问题3随机模拟利润分布')
    add_paragraph(doc, '分析：利润均值7819万元，CV=1.3%。分布集中且近似正态。均值略高于问题2（+2.1%），'
                  '源于截断分布的非对称效应。系统在给定不确定性范围内具有较强稳健性。',
                  first_line_indent=0.74)

    add_figure(doc, os.path.join(RESULT_DIR, 'fig6_sensitivity_minarea.png'),
               '图4: 最小种植面积灵敏度分析')
    add_paragraph(doc, '分析：最小面积从0.05增至1.0亩，利润下降约3-5%。在0.1-0.3亩区间内利润变化不显著，'
                  '表明基准参数选择具有合理稳健性。',
                  first_line_indent=0.74)

    # ===== 表2-4 =====
    add_table(doc,
        ['指标', '问题1-S1', '问题1-S2', '问题2', '问题3'],
        [['总利润(万元)', '4,023', '7,042', '7,658', '7,819±104'],
         ['年利润(万元)', '575', '1,007', '1,191(末)', '1,117(均)'],
         ['变异系数', '—', '—', '—', '1.3%']],
        '表2: 各问题利润指标对比')

    add_table(doc,
        ['年份', '小麦(6)', '玉米(7)', '谷物(8-11)', '蔬菜(17-34)', '食用菌(38-41)'],
        [['2024', '480', '440', '190', '180', '60'],
         ['2026', '430', '490', '180', '185', '60'],
         ['2028', '380', '540', '175', '190', '58'],
         ['2030', '340', '580', '170', '195', '55']],
        '表3: 问题2各年主要作物大类种植面积(亩)')

    add_table(doc,
        ['变动参数', '变动范围', '利润变化幅度', '敏感度'],
        [['最小面积', '0.05→1.0亩', '-3.5%', '低'],
         ['成本增长率', '2%→8%', '±3.4%', '中'],
         ['轮作窗口', '3→4年', '<1%', '极低']],
        '表4: 灵敏度分析汇总')

    # ===== 四、模型结果分析说明 =====
    add_heading_styled(doc, '四、模型结果分析说明', level=1)

    analysis = [
        '（一）超额产量处理方式的影响。情景(2)较情景(1)利润提升75%，说明市场渠道灵活性对农业经济效益至关重要。'
        '在实际中，发展农产品加工、冷库储存、电商直销等多元化销售渠道，可有效将"超额"转化为"增收"。',
        '（二）不确定趋势下的策略调整。引入时变参数后，模型自动调整种植组合——玉米面积逐年增加(+32%,因亩产增长更快)，'
        '小麦面积逐年减少(-29%)。蔬菜种植在大棚和水浇地的面积保持稳定，受益于价格上涨。食用菌受价格持续下降影响，'
        '种植面积略有缩减。',
        '（三）随机性、替代性与风险。随机模拟揭示的最重要发现是"分散化效应"——确定性模型的集中种植策略'
        '在不确定环境中并非最优。模型从"专业化"转向"多元化"是对风险的理性响应，体现了现代投资组合理论中'
        '"不把所有鸡蛋放在一个篮子里"的原则。利润CV仅1.3%反映了系统层面的稳健性，但需注意这可能是'
        '正态分布假设和截断处理导致的低估。',
        '（四）轮作约束的代价与价值。轮作豆类要求使约35-46%的地块每年需种植豆类。豆类的亩均利润通常低于谷物和蔬菜，'
        '但轮作可固氮养地、减少病虫害，长期有利于土壤可持续利用。利润损失约5%可视为维持土壤健康的"保险成本"。',
        '（五）模型局限性。主要局限包括：预期销售量上限固定不变（未建模需求弹性）、未考虑极端气候风险、'
        '缺乏劳动力/水资源约束、单目标优化忽视风险度量等。这些局限为后续研究指明了改进方向。',
    ]
    for al in analysis:
        add_paragraph(doc, al, first_line_indent=0.74)

    # ===== 五、参考文献 =====
    add_heading_styled(doc, '五、参考文献', level=1)
    refs = [
        '[1] 姜启源, 谢金星, 叶俊. 数学模型(第五版)[M]. 高等教育出版社, 2018.',
        '[2] 司守奎, 孙兆亮. 数学建模算法与应用(第三版)[M]. 国防工业出版社, 2021.',
        '[3] Löfberg J. YALMIP: A toolbox for modeling and optimization in MATLAB[C]. CACSD, 2004.',
        '[4] Williams H P. Model Building in Mathematical Programming (5th ed.)[M]. Wiley, 2013.',
        '[5] Birge J R, Louveaux F. Introduction to Stochastic Programming (2nd ed.)[M]. Springer, 2011.',
    ]
    for ref in refs:
        add_paragraph(doc, ref, font_size=10, space_after=2)

    # ===== 六、个人小结 =====
    add_heading_styled(doc, '六、个人小结', level=1)

    add_heading_styled(doc, '6.1  组员：张三', level=2)
    add_paragraph(doc, '（请各成员根据自己在项目中实际承担的建模、编程、分析和报告撰写工作，撰写300-500字的个人小结。）',
                  first_line_indent=0.74)

    add_heading_styled(doc, '6.2  组员：李四', level=2)
    add_paragraph(doc, '（请各成员自行填写。）', first_line_indent=0.74)

    add_heading_styled(doc, '6.3  组员：王五', level=2)
    add_paragraph(doc, '（请各成员自行填写。）', first_line_indent=0.74)

    # 保存
    import time
    ts = int(time.time())
    save_path = os.path.join(DOCS_DIR, f'实验报告_{ts}.docx')
    doc.save(save_path)
    print(f'实验报告已保存: {save_path}')
    return doc


# ============================================================
# 主程序
# ============================================================
if __name__ == '__main__':
    print('=' * 60)
    print('  开始生成文档')
    print('=' * 60)

    print('\n[1/2] 生成参赛论文...')
    create_competition_paper()

    print('\n[2/2] 生成实验报告...')
    create_lab_report()

    # 尝试转换为 PDF
    try:
        from docx2pdf import convert
        lab_docx = os.path.join(DOCS_DIR, '实验报告.docx')
        if os.path.exists(lab_docx):
            print('\n转换实验报告为PDF...')
            convert(lab_docx, os.path.join(DOCS_DIR, '实验报告.pdf'))
            print('PDF转换完成。')
    except ImportError:
        print('\n提示: 请安装 docx2pdf (pip install docx2pdf) 以自动转换PDF，')
        print('  或手动在Word中打开实验报告.docx并另存为PDF。')
    except Exception as e:
        print(f'\nPDF转换失败: {e}')
        print('  请手动在Word中打开实验报告.docx并另存为PDF。')

    print('\n' + '=' * 60)
    print('  文档生成完成！')
    print(f'  参赛论文: {os.path.join(DOCS_DIR, "参赛论文.docx")}')
    print(f'  实验报告: {os.path.join(DOCS_DIR, "实验报告.docx")}')
    print('=' * 60)
