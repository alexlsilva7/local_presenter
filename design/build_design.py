"""Author the editable Local Presenter design through FigCraft command scripts."""
import json
import sys
from pathlib import Path

sys.path.insert(0, r'C:\Users\alexl\.codex\tools\figcraft\python-libs')
import qrcode

ROOT = Path(__file__).resolve().parent
ROOT.mkdir(exist_ok=True)
C = dict(bg='#F6F7F3', white='#FFFFFF', ink='#1E3029', muted='#5F7068',
         line='#DDE4DE', green='#245C43', lime='#D9EDAB', pale='#EAF1E7',
         dark='#111D18', darktext='#B4C4BA', amber='#85541C', amberbg='#FFF0D7',
         red='#A73D32', redbg='#FBECE8')
steps = []
counter = 0
def cmd(command, params, alias=None):
    v = dict(command=command, params=params)
    if alias: v['as'] = alias
    steps.append(v)
def ref(n): return {'$ref': n}
def node(kind, parent=None, x=0, y=0, w=None, h=None, name='', **props):
    global counter
    counter += 1
    alias = f'n{counter}'
    p = dict(type=kind, x=x, y=y, name=name or kind, select=False)
    if parent: p['parent'] = ref(parent)
    if w is not None: p['width'] = w
    if h is not None: p['height'] = h
    if props: p['props'] = props
    cmd('node.create', p, alias)
    return alias
def frame(parent, x,y,w,h,name,fill, radius=0,stroke=None):
    p=dict(fill=fill, cornerRadius=radius, clip=True)
    if stroke: p.update(stroke=stroke,strokeWeight=1)
    return node('frame',parent,x,y,w,h,name,**p)
def box(p,x,y,w,h,fill,r=0,stroke=None,name='Surface'):
    props=dict(fill=fill,cornerRadius=r)
    if stroke: props.update(stroke=stroke,strokeWeight=1)
    return node('rectangle',p,x,y,w,h,name,**props)
def text(p,x,y,s,size=16,color=None,w=None,h=None,bold=False,align='left',name=None):
    return node('text',p,x,y,w,h,name or s[:60],characters=s,fontFamily='Inter',
        fontStyle='SemiBold' if bold else 'Regular',fontSize=size,
        fill=color or C['ink'],lineHeight=f'{140 if size<24 else 120}%',
        textAlign=align,textAutoResize='height' if w else 'widthAndHeight')
def line(p,x,y,w,color=None,h=1): return box(p,x,y,w,h,color or C['line'])
def dot(p,x,y,color,r=4): return node('ellipse',p,x,y,r*2,r*2,'Status indicator',fill=color)
def icon(p,x,y,kind,color=None,size=24):
    f=frame(p,x,y,size,size,f'Icon / {kind}','none')
    paths={
      'arrow':'M5 12H19M13 6L19 12L13 18',
      'back':'M19 12H5M11 6L5 12L11 18',
      'upload':'M12 16V3M7 8L12 3L17 8M4 15V21H20V15',
      'file':'M14 3H5V21H19V8L14 3ZM14 3V8H19M8 12H16M8 16H14',
      'screen':'M3 4H21V17H3ZM8 21H16M12 17V21',
      'wifi':'M3 8Q12 0 21 8M6 12Q12 6 18 12M9 16Q12 13 15 16M12 20H12.1',
      'people':'M9 13C5 13 3 15 3 20H15C15 15 13 13 9 13ZM9 3A4 4 0 1 0 9 11A4 4 0 1 0 9 3M17 4C22 5 22 10 18 12M18 14C21 15 22 17 22 20',
      'copy':'M8 8H21V21H8ZM16 8V3H3V16H8',
      'check':'M4 12L9 17L20 6',
      'close':'M5 5L19 19M19 5L5 19',
      'fullscreen':'M3 9V3H9M15 3H21V9M21 15V21H15M9 21H3V15',
      'settings':'M4 7H20M4 17H20M9 3V11M16 13V21',
      'play':'M7 4L20 12L7 20Z',
      'black':'M3 4H21V20H3ZM6 7L18 17',
      'qr':'M3 3H9V9H3ZM15 3H21V9H15ZM3 15H9V21H3ZM15 15H18V18H21V21H15ZM21 12V14M12 3V6M12 11V14',
      'info':'M12 10V18M12 6V6.1M12 2A10 10 0 1 0 12 22A10 10 0 1 0 12 2',
      'refresh':'M20 8A9 9 0 0 0 4 7L2 11M2 5V11H8M4 16A9 9 0 0 0 20 17L22 13M22 19V13H16',
      'folder':'M3 6H10L12 9H21V21H3Z',
    }
    node('vector',f,0,0,None,None,kind,path=paths.get(kind,paths['screen']),fill='none',stroke=color or C['ink'],strokeWeight=1.7,strokeCap='round',strokeJoin='round')
    return f
def button(p,x,y,w,label,kind='primary',glyph=None):
    bg,fg,border = (C['green'],C['white'],None) if kind=='primary' else (C['white'],C['ink'],C['line'])
    if kind=='dark': bg,fg,border=C['lime'],C['dark'],None
    if kind=='danger': bg,fg,border=C['redbg'],C['red'],None
    b=frame(p,x,y,w,48,label,bg,12,border)
    if glyph: icon(b,16,12,glyph,fg); tx=48
    else: tx=0
    text(b,tx,13,label,15,fg,w=w-tx,align='left' if glyph else 'center',bold=True)
    return b
def chip(p,x,y,label,kind='green',w=None):
    bg,fg=(C['pale'],C['green']) if kind=='green' else (C['amberbg'],C['amber'])
    w=w or len(label)*7.2+32
    f=frame(p,x,y,w,30,label,bg,15)
    dot(f,12,11,fg,4)
    text(f,26,6,label,12,fg,bold=True)
    return f
def brand(p,x=32,y=24,dark=False):
    fg=C['white'] if dark else C['ink']
    b=frame(p,x,y,32,32,'Local Presenter mark',C['lime'] if dark else C['green'],9)
    box(b,7,8,16,11,'none',2,C['dark'] if dark else C['white'])
    line(b,14,19,2,C['dark'] if dark else C['white'],4)
    text(p,x+44,y+4,'Local Presenter',18,fg,bold=True)
def shell(name,x,y,subtitle='Sua apresentação, perto de todos.'):
    f=frame(None,x,y,1440,960,name,C['bg'])
    box(f,0,0,1440,80,C['white'])
    brand(f)
    text(f,244,30,subtitle,14,C['muted'])
    chip(f,1228,25,'Rede local',w=126)
    icon(f,1380,28,'settings',C['muted'])
    line(f,0,79,1440)
    return f
def sidebar(p,active='Preparar'):
    box(p,0,80,220,880,C['white'])
    line(p,219,80,1,h=880)
    text(p,28,112,'APRESENTAÇÃO',11,C['muted'],bold=True)
    for i,(label,glyph) in enumerate([('Preparar','file'),('Apresentar','screen'),('Compartilhar','qr')]):
        yy=148+i*58
        if label==active: box(p,16,yy,188,48,C['pale'],10)
        icon(p,28,yy+12,glyph,C['green'] if label==active else C['muted'])
        text(p,64,yy+14,label,14,C['green'] if label==active else C['muted'],bold=label==active)
    box(p,16,770,188,164,C['bg'],12)
    icon(p,32,786,'wifi',C['green'])
    text(p,32,824,'Na mesma rede.',14,bold=True)
    text(p,32,852,'Seus alunos acompanham\npelo navegador.',12,C['muted'],w=158)
    text(p,32,904,'Funciona sem internet',11,C['green'])
def qr(p,x,y,size):
    f=frame(p,x,y,size,size,'QR / http://192.168.1.20:8080/',C['white'],12)
    q=qrcode.QRCode(error_correction=qrcode.constants.ERROR_CORRECT_M,box_size=1,border=0)
    q.add_data('http://192.168.1.20:8080/')
    q.make(fit=True)
    m=q.get_matrix(); s=size/(len(m)+8)
    path=' '.join(f'M{xx*s:.3f} {yy*s:.3f}h{s:.3f}v{s:.3f}h{-s:.3f}Z' for yy,row in enumerate(m) for xx,v in enumerate(row) if v)
    node('vector',f,4*s,4*s,None,None,'QR Code scannable / example address',path=path,fill=C['dark'])
    return f
def slide(p,x,y,w,variant=2,name='Slide'):
    h=w*9/16
    f=frame(p,x,y,w,h,name,C['green'],max(3,w*.014))
    k=w/840
    def t(a,b,s,z,c=None,bold=False,ww=None): return text(f,a*k,b*k,s,z*k,c or C['white'],w=ww*k if ww else None,bold=bold)
    def bx(a,b,c,d,co,r=0): return box(f,a*k,b*k,c*k,d*k,co,r*k)
    t(40,30,'TECNOLOGIA  /  AULA 04',12,C['lime'],True)
    if variant==0:
        t(40,112,'Redes de\ncomputadores',54,bold=True,ww=650)
        t(42,322,'Conexões que aproximam pessoas.',19,C['lime'])
        for a,b,rr in [(680,120,50),(720,300,22),(590,245,32)]:
            node('ellipse',f,a*k,b*k,rr*2*k,rr*2*k,'Network node',fill='none',stroke=C['lime'],strokeWeight=2*k)
    elif variant==1:
        t(40,94,'O que é uma rede?',43,bold=True)
        t(42,174,'Dispositivos conectados para compartilhar\ninformações e recursos.',23,C['lime'],ww=700)
        for i,s in enumerate(['Comunicação','Compartilhamento','Colaboração']):
            bx(42+i*252,304,232,76,'#397054',12)
            t(60+i*252,327,s,18,bold=True)
    elif variant==2:
        t(40,86,'Como a informação\npercorre uma rede?',42,bold=True,ww=730)
        for i,(s,sub,g) in enumerate([('Dispositivo','Envia a mensagem','screen'),('Roteador','Encontra o caminho','wifi'),('Destino','Recebe a informação','screen')]):
            xx=48+i*266
            bx(xx,240,206,136,'#356C50',14)
            icon(f,(xx+19)*k,260*k,g,C['lime'],24*k)
            t(xx+18,302,s,21,bold=True)
            t(xx+18,341,sub,12,C['lime'])
            if i<2:
                node('vector',f,(xx+220)*k,296*k,None,None,'Connector',path=f'M0 0H{30*k}M{22*k} {-8*k}L{30*k} 0L{22*k} {8*k}',fill='none',stroke=C['lime'],strokeWeight=2*k)
    else:
        t(40,94,'Uma rede.\nMuitas possibilidades.',44,bold=True,ww=710)
        t(42,276,'Agora é com vocês: quais dispositivos\nfazem parte da nossa rede?',24,C['lime'],ww=720)
    line(f,40*k,420*k,760*k,'#598168',1*k)
    t(40,437,'REDES DE COMPUTADORES',10,C['lime'],True)
    t(770,433,f'{variant+1:02}',14,C['lime'],True)
    return f
def link(source,dest): cmd('proto.interaction.add',dict(id=ref(source),dest=ref(dest),transition={'type':'dissolve'},durationMs=160))

# Semantic tokens are genuinely stored in the FigCraft document.
cmd('variable.createCollection',{'name':'Local Presenter / Colors','modes':['Light']},'colors')
for name,value in C.items(): cmd('variable.create',{'collection':ref('colors'),'name':name,'type':'color','value':value})
for name,value in [('Background',C['bg']),('Primary / Forest',C['green']),('Accent / Lime',C['lime']),('Text / Primary',C['ink'])]:
    cmd('style.create',{'type':'paint','name':name,'value':[value]})

# 01 — Empty import state.
home=shell('01 · Importar apresentação',0,0)
sidebar(home)
text(home,260,126,'Tudo pronto para a próxima aula?',32,bold=True)
text(home,260,174,'Escolha sua apresentação. O resto acontece na mesma rede.',16,C['muted'])
text(home,261,232,'01  PREPARAR',12,C['green'],bold=True)
text(home,453,232,'02  COMPARTILHAR',12,C['muted'])
text(home,688,232,'03  APRESENTAR',12,C['muted'])
upload=frame(home,260,280,1148,380,'Import drop zone',C['white'],20,C['line'])
box(upload,530,54,88,88,C['pale'],22)
icon(upload,562,86,'upload',C['green'])
text(upload,0,166,'Sua aula começa aqui',28,bold=True,w=1148,align='center')
text(upload,0,212,'Arraste um PDF ou uma sequência de imagens para esta área.',16,C['muted'],w=1148,align='center')
import_btn=button(upload,468,266,212,'Escolher arquivo',glyph='folder')
text(upload,0,334,'PDF, PNG ou JPG',12,C['muted'],w=1148,align='center')
box(home,260,692,1148,162,C['pale'],16)
text(home,288,720,'Do seu computador para toda a turma.',21,bold=True)
for i,(title,sub) in enumerate([('Prepare os slides','Exporte seu PowerPoint ou Google Slides em PDF.'),('Mostre o QR Code','Os alunos abrem o site pelo celular ou computador.'),('Apresente no seu ritmo','Todos acompanham o slide que você escolher.')]):
    xx=288+i*368
    dot(home,xx,768,C['green'],12)
    text(home,xx+8,767,str(i+1),12,C['white'],bold=True)
    text(home,xx+36,764,title,14,bold=True)
    text(home,xx+36,791,sub,12,C['muted'],w=290)

# 02 — Ready to share.
ready=shell('02 · Preparar slides',1520,0)
sidebar(ready)
text(ready,260,124,'Redes de computadores',30,bold=True)
text(ready,260,170,'redes_de_computadores.pdf  ·  12 slides',14,C['muted'])
replace_btn=button(ready,1200,128,208,'Trocar arquivo',kind='secondary',glyph='file')
chip(ready,260,218,'Apresentação pronta',w=184)
text(ready,260,278,'Confira os slides',19,bold=True)
text(ready,260,308,'Tudo certo? Compartilhe o acesso com a turma.',14,C['muted'])
thumbs=[]
for i in range(6):
    xx=260+(i%3)*390; yy=340+(i//3)*262
    fr=frame(ready,xx,yy,368,246,f'Slide {i+1:02} card',C['white'],12,C['line'])
    sl=slide(fr,8,8,352,i%4)
    text(fr,12,218,f'{i+1:02}  '+['Abertura','O que é uma rede?','O caminho da informação','Na prática','Conexões','Revisão'][i],12,bold=True)
    thumbs.append(fr)
text(ready,260,863,'Exibindo 6 de 12 slides',12,C['muted'])
line(ready,244,888,1180)
text(ready,260,910,'Próximo passo: mostrar o QR Code aos alunos.',13,C['muted'])
start_btn=button(ready,1118,900,290,'Iniciar compartilhamento',glyph='arrow')

# 03 — Live presenter.
live=shell('03 · Apresentador ao vivo',3040,0,'Redes de computadores')
box(live,0,80,220,880,C['white'])
line(live,219,80,1,h=880)
text(live,24,108,'SLIDES',11,C['muted'],bold=True)
text(live,158,108,'12',12,C['muted'])
live_items=[]
for i in range(4):
    yy=150+i*174
    live_items.append(box(live,12,yy-6,196,160,C['pale'] if i==2 else C['white'],12,C['green'] if i==2 else None))
    slide(live,24,yy+6,172,i)
    text(live,26,yy+118,f'{i+1:02}  '+['Abertura','O que é uma rede?','O caminho da informação','Na prática'][i],11,C['green'] if i==2 else C['muted'],w=180,bold=i==2)
text(live,24,912,'↑ ↓  Navegar pelos slides',11,C['muted'])
chip(live,248,104,'Ao vivo',w=104)
text(live,370,111,'Slide 3 de 12',14,C['muted'])
slide(live,248,154,840,2,'Slide atual / 03')
prev_btn=button(live,248,654,150,'Anterior','secondary','back')
next_btn=button(live,922,654,166,'Próximo',glyph='arrow')
black_btn=button(live,570,654,196,'Tela preta','secondary','black')
text(live,248,742,'A turma vê exatamente este slide.',15,bold=True)
text(live,248,775,'Use as setas do teclado ou selecione uma miniatura para navegar.',14,C['muted'])
line(live,248,832,840)
text(live,248,858,'ATALHOS',11,C['muted'],bold=True)
for i,(key,desc) in enumerate([('← →','Navegar'),('B','Tela preta'),('Q','Mostrar QR')]):
    xx=248+i*250
    box(live,xx,886,52,32,C['white'],6,C['line'])
    text(live,xx,893,key,12,w=52,align='center',bold=True)
    text(live,xx+66,893,desc,13,C['muted'])
text(live,1120,108,'A SEGUIR',11,C['muted'],bold=True)
slide(live,1120,140,288,3)
text(live,1120,318,'04  Na prática',14,bold=True)
box(live,1120,368,288,156,C['white'],14,C['line'])
icon(live,1140,388,'people',C['green'])
text(live,1176,390,'28 conectados',19,bold=True)
text(live,1140,436,'Acompanhando pelo navegador',12,C['muted'])
chip(live,1140,471,'Compartilhamento ativo',w=238)
qr_btn=button(live,1120,548,288,'Mostrar QR Code','secondary','qr')
text(live,1120,626,'ENDEREÇO DA APRESENTAÇÃO',10,C['muted'],bold=True)
text(live,1120,653,'192.168.1.20:8080',16,bold=True)
text(live,1120,684,'Mesma rede Wi-Fi ou cabo.',12,C['muted'])
end_btn=button(live,1120,880,288,'Encerrar apresentação','danger')

# 04 — QR screen, readable on a projector.
share=shell('04 · QR para a turma',4560,0,'Compartilhar com a turma')
back_share=button(share,48,112,230,'Voltar à apresentação','secondary','back')
chip(share,1170,120,'28 conectados',w=202)
text(share,80,252,'A aula também\nna sua tela.',60,bold=True,w=660)
text(share,84,426,'Acompanhe cada slide no seu celular,\ntablet ou computador.',23,C['muted'],w=630)
for i,(title,sub) in enumerate([('Conecte-se à mesma rede','Use a rede Wi-Fi indicada pelo professor.'),('Escaneie o QR Code','A câmera do celular abre a apresentação.')]):
    yy=562+i*102
    box(share,84,yy,44,44,C['green'],14)
    text(share,84,yy+10,str(i+1),19,C['white'],w=44,align='center',bold=True)
    text(share,148,yy+1,title,20,bold=True)
    text(share,148,yy+38,sub,15,C['muted'])
box(share,818,208,542,598,C['white'],24,C['line'])
qr(share,889,242,400)
text(share,846,659,'Ou digite no navegador:',14,C['muted'],w=486,align='center')
text(share,846,696,'http://192.168.1.20:8080',25,bold=True,w=486,align='center')
copy_btn=button(share,971,744,236,'Copiar endereço','secondary','copy')
line(share,80,856,1280)
text(share,80,884,'Redes de computadores',16,bold=True)
text(share,930,886,'Sem instalar nada. É só abrir e acompanhar.',14,C['muted'])

# 05 — Desktop audience.
viewer=frame(None,6080,0,1440,960,'05 · Espectador desktop',C['dark'])
brand(viewer,32,24,True)
chip(viewer,1220,24,'Ao vivo',w=108)
icon(viewer,1376,28,'fullscreen',C['white'])
text(viewer,64,116,'Redes de computadores',20,C['white'],bold=True)
text(viewer,1200,120,'SLIDE 03 / 12',12,C['darktext'],bold=True)
slide(viewer,64,178,1312,2,'Slide sincronizado')
text(viewer,64,938,'Você está acompanhando o apresentador.',12,C['darktext'])

# Audience mobile states.
def mobile(name,x,y,status='Ao vivo',warning=False):
    f=frame(None,x,y,390,844,name,C['dark'],28)
    text(f,24,14,'9:41',13,C['white'],bold=True)
    text(f,290,14,'Wi-Fi  100%',11,C['darktext'])
    box(f,12,44,366,42,'#22332A',12)
    text(f,12,56,'192.168.1.20:8080',13,C['darktext'],w=366,align='center')
    brand(f,20,114,True)
    chip(f,20,172,status,'amber' if warning else 'green',w=146 if warning else 98)
    line(f,20,220,350,'#34473A')
    return f
mobile_live=mobile('06 · Aluno no celular',0,1080)
text(mobile_live,20,246,'Redes de\ncomputadores',27,C['white'],w=350,bold=True)
text(mobile_live,20,327,'SLIDE 03 / 12',11,C['darktext'],bold=True)
slide(mobile_live,16,365,358,2)
text(mobile_live,20,598,'No mesmo ritmo da aula.',18,C['white'],bold=True)
text(mobile_live,20,635,'Os slides mudam automaticamente\nquando o professor avança.',14,C['darktext'],w=350)
full_mobile=button(mobile_live,20,732,350,'Ver em tela cheia','dark','fullscreen')
box(mobile_live,133,824,124,4,C['darktext'],2)
reconnect=mobile('07 · Aluno reconectando',470,1080,'Reconectando',True)
text(reconnect,20,246,'Redes de\ncomputadores',27,C['white'],w=350,bold=True)
text(reconnect,20,327,'ÚLTIMO SLIDE RECEBIDO  ·  03 / 12',10,C['darktext'],bold=True)
slide(reconnect,16,365,358,2)
box(reconnect,20,600,350,102,'#392D1D',12)
icon(reconnect,36,617,'refresh','#F6C78C')
text(reconnect,72,616,'A conexão caiu por um instante.',13,'#FFE4BD',w=282,bold=True)
text(reconnect,72,648,'Estamos tentando novamente.\nMantenha o Wi-Fi conectado.',12,'#F6C78C',w=282)
retry=button(reconnect,20,732,350,'Tentar novamente','dark','refresh')
waiting=mobile('08 · Aguardando início',940,1080)
icon(waiting,178,316,'screen',C['lime'],40)
text(waiting,20,402,'Você já está\nno lugar certo.',31,C['white'],w=350,align='center',bold=True)
text(waiting,32,498,'A apresentação começa em instantes.\nO primeiro slide aparecerá aqui.',15,C['darktext'],w=326,align='center')
chip(waiting,78,592,'Conectado ao apresentador',w=238)
text(waiting,20,759,'Pode deixar esta página aberta.',13,C['darktext'],w=350,align='center')
ended=mobile('09 · Apresentação encerrada',1410,1080)
icon(ended,178,312,'check',C['lime'],40)
text(ended,20,402,'Até a\npróxima aula.',34,C['white'],w=350,align='center',bold=True)
text(ended,32,505,'O professor encerrou a apresentação.\nVocê já pode fechar esta página.',15,C['darktext'],w=326,align='center')

# 10 — Components / visual language.
ds=shell('10 · Sistema visual e componentes',1900,1080,'Design system / v1')
text(ds,48,124,'Feito para apresentar com tranquilidade.',32,bold=True)
text(ds,48,176,'Hierarquia clara, ações previsíveis e espaço para o conteúdo.',16,C['muted'])
text(ds,48,246,'01 / CORES',12,C['green'],bold=True)
for i,(label,key) in enumerate([('Forest','green'),('Lime','lime'),('Canvas','bg'),('Ink','ink'),('Muted','muted'),('Border','line')]):
    xx=48+i*222
    box(ds,xx,280,198,90,C[key],14,C['line'] if key in ('bg','lime') else None)
    text(ds,xx,385,label,15,bold=True)
    text(ds,xx,412,C[key],12,C['muted'])
text(ds,48,480,'02 / TIPOGRAFIA',12,C['green'],bold=True)
text(ds,48,520,'Inter',56,bold=True)
text(ds,48,604,'Uma aula. Todas as telas.',28,bold=True)
text(ds,48,656,'Texto de apoio claro e direto. Corpo 16 / 22.',16,C['muted'])
text(ds,48,692,'Rótulos e metadados · 12 / 17',12,C['muted'])
text(ds,728,480,'03 / AÇÕES E ESTADOS',12,C['green'],bold=True)
sample_primary=button(ds,728,526,260,'Iniciar compartilhamento',glyph='arrow')
sample_secondary=button(ds,1012,526,280,'Mostrar QR Code','secondary','qr')
sample_danger=button(ds,728,594,260,'Encerrar apresentação','danger')
sample_focus=button(ds,1012,594,280,'Escolher arquivo','secondary','folder')
box(ds,1008,590,288,56,'none',15,C['green'])
chip(ds,728,674,'Ao vivo',w=110)
chip(ds,862,674,'Reconectando','amber',w=162)
chip(ds,1048,674,'Pronto para apresentar',w=224)
text(ds,48,780,'04 / PRINCÍPIOS DE INTERAÇÃO',12,C['green'],bold=True)
for i,(title,body) in enumerate([('Um próximo passo claro','A ação principal sempre aparece com destaque.'),('Estado visível','Texto e ícone acompanham a cor de cada estado.'),('Conteúdo em primeiro plano','O visualizador tem apenas o essencial para acompanhar.')]):
    xx=48+i*452
    text(ds,xx,824,title,18,bold=True)
    text(ds,xx,860,body,14,C['muted'],w=408)
cmd('component.createMultiple',{'ids':[ref(sample_primary),ref(sample_secondary),ref(sample_danger),ref(sample_focus)]})

# Additional presenter states preserve the app shell during slide navigation.
def presenter_state(name,x,y,variant,blacked=False):
    p=shell(name,x,y,'Redes de computadores')
    box(p,0,80,220,880,C['white'])
    line(p,219,80,1,h=880)
    text(p,24,108,'SLIDES',11,C['muted'],bold=True)
    items=[]
    for i in range(4):
        yy=150+i*174
        tile=frame(p,12,yy-6,196,160,f'Go to slide {i+1}',C['pale'] if i==variant else C['white'],12,C['green'] if i==variant else None)
        slide(tile,12,12,172,i)
        text(tile,14,124,f'{i+1:02}  '+['Abertura','O que é uma rede?','O caminho da informação','Na prática'][i],11,C['green'] if i==variant else C['muted'],w=176,bold=i==variant)
        items.append(tile)
    chip(p,248,104,'Tela preta ativa' if blacked else 'Ao vivo',w=174 if blacked else 104)
    text(p,442 if blacked else 370,111,f'Slide {variant+1} de 12',14,C['muted'])
    if blacked:
        box(p,248,154,840,472.5,'#000000',12)
    else: slide(p,248,154,840,variant)
    prv=button(p,248,654,150,'Anterior','secondary','back')
    nxt=button(p,922,654,166,'Próximo',glyph='arrow')
    blk=button(p,570,654,196,'Voltar aos slides' if blacked else 'Tela preta','secondary','black')
    text(p,248,742,'A turma vê a tela preta.' if blacked else 'A turma vê exatamente este slide.',15,bold=True)
    text(p,248,775,'Pressione B para voltar aos slides.' if blacked else 'Use as setas do teclado ou selecione uma miniatura para navegar.',14,C['muted'])
    text(p,1120,108,'A SEGUIR',11,C['muted'],bold=True)
    slide(p,1120,140,288,min(variant+1,3))
    box(p,1120,368,288,156,C['white'],14,C['line'])
    icon(p,1140,388,'people',C['green'])
    text(p,1176,390,'28 conectados',19,bold=True)
    text(p,1140,436,'Acompanhando pelo navegador',12,C['muted'])
    chip(p,1140,471,'Compartilhamento ativo',w=238)
    q=button(p,1120,548,288,'Mostrar QR Code','secondary','qr')
    text(p,1120,626,'ENDEREÇO DA APRESENTAÇÃO',10,C['muted'],bold=True)
    text(p,1120,653,'192.168.1.20:8080',16,bold=True)
    e=button(p,1120,880,288,'Encerrar apresentação','danger')
    return dict(root=p,prev=prv,next=nxt,black=blk,qr=q,end=e,items=items)
earlier=presenter_state('11 · Apresentador slide anterior',3420,1080,1)
later=presenter_state('12 · Apresentador próximo slide',4940,1080,3)
black=presenter_state('13 · Apresentador tela preta',6460,1080,2,True)
first=presenter_state('17 · Apresentador primeiro slide',3420,2120,0)
fullscreen=frame(None,0,2040,844,390,'14 · Aluno em tela cheia',C['dark'],20)
slide(fullscreen,75,0,694,2)
exit_full=button(fullscreen,24,326,204,'Sair da tela cheia','secondary','fullscreen')
confirm=frame(None,940,2040,520,310,'15 · Confirmar encerramento',C['white'],20,C['line'])
text(confirm,32,32,'Encerrar a apresentação?',25,bold=True,w=456)
text(confirm,32,88,'Os espectadores verão uma mensagem de\nencerramento. Você poderá iniciar outra aula.',15,C['muted'],w=456)
cancel_end=button(confirm,32,218,190,'Continuar aula','secondary')
confirm_end=button(confirm,246,218,242,'Encerrar apresentação','danger')
finished=shell('16 · Apresentador encerrado',1900,2120,'Compartilhamento finalizado')
text(finished,0,308,'Apresentação encerrada.',38,bold=True,w=1440,align='center')
text(finished,0,374,'A turma já recebeu a mensagem de encerramento.',18,C['muted'],w=1440,align='center')
restart=button(finished,588,460,264,'Preparar outra apresentação',glyph='file')

# Prototype navigation with real FigCraft interactions.
for a,b in [(import_btn,ready),(replace_btn,home),(start_btn,share),(back_share,live),(qr_btn,share),(retry,mobile_live),(full_mobile,fullscreen),(exit_full,mobile_live),(prev_btn,earlier['root']),(next_btn,later['root']),(black_btn,black['root']),(black['black'],live),(cancel_end,live),(confirm_end,finished),(restart,home)]: link(a,b)
for state in [first,earlier,later,black]:
    link(state['qr'],share)
    if state!=first: link(state['prev'],live if state==later else first['root'] if state==earlier else earlier['root'])
    if state!=later: link(state['next'],earlier['root'] if state==first else live if state==earlier else later['root'])
    if state!=black: link(state['black'],black['root'])
    for idx,item in enumerate(state['items']):
        link(item,[first['root'],earlier['root'],live,later['root']][idx])
for idx,item in enumerate(live_items): link(item,[first['root'],earlier['root'],live,later['root']][idx])
for source in [end_btn,first['end'],earlier['end'],later['end'],black['end']]:
    cmd('proto.interaction.add',{'id':ref(source),'action':{'type':'openOverlay','dest':ref(confirm),'position':'center','close_on_outside':True,'background':'#00000066'}})
for source in [live,earlier['root'],later['root'],black['root']]:
    cmd('proto.interaction.add',{'id':ref(source),'trigger':{'type':'keyPress','key':'Q'},'dest':ref(share)})
    cmd('proto.interaction.add',{'id':ref(source),'trigger':{'type':'keyPress','key':'B'},'dest':ref(live if source==black['root'] else black['root'])})
for n,label in [(home,'Apresentador / Preparar e compartilhar'),(mobile_live,'Aluno / Acompanhar a aula'),(viewer,'Espectador / Desktop')]:
    cmd('proto.flow.add',{'start':ref(n),'name':label})
cmd('proto.presentOptions',{'scale':'fit','deviceFrame':False,'hotspotHints':True})

(ROOT/'figcraft-commands.json').write_text(json.dumps(steps,ensure_ascii=False,indent=2),encoding='utf-8')
(ROOT/'frames.json').write_text(json.dumps(dict(home=home,ready=ready,live=live,share=share,viewer=viewer,mobile=mobile_live,reconnect=reconnect,waiting=waiting,ended=ended,system=ds),indent=2),encoding='utf-8')
print(f'{len(steps)} FigCraft commands written to {ROOT}')
