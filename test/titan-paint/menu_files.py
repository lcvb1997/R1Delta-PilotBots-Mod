# The two .menu files of the paint picker: the game's own Titan loadout menu with one more button, and the picker.
import re
M='paint/orig/resource/ui/menus/'
def loadout():
    t=open(M+'edittitanloadout.menu',encoding='latin1',newline='').read(); nl='\r\n' if '\r\n' in t else '\n'; t=t.replace('\r\n','\n')
    def sub(a,b,s):
        assert s.count(a)==1,(a,s.count(a)); return s.replace(a,b)
    t=sub('navDown\t\t\t\t\tBtnEditTitanOS','navDown\t\t\t\t\tBtnEditTitanPaint',t)
    new='''		BtnEditTitanPaint
		{
			ControlName				BaseModHybridButton
			InheritProperties		DefaultButton
			classname				TitanPaintClass
			scriptID				20
			pin_to_sibling			BtnEditTitanDecal
			pin_corner_to_sibling	0
			pin_to_sibling_corner	2
			navUp					BtnEditTitanDecal
			navDown					BtnEditTitanOS
			labelText				"Titan paint"
		}

'''
    a,b=t.split('\t\tBtnEditTitanOS\n',1); i=b.index('\t\t}\n'); o=b[:i]
    assert o.count('BtnEditTitanDecal')==2; b=o.replace('BtnEditTitanDecal','BtnEditTitanPaint')+b[i:]
    return (a+new+'\t\tBtnEditTitanOS\n'+b).replace('\n',nl)
COLS,ROWS=3,4
def picker(n):
    """a grid of COLS x ROWS buttons that shows a part of the n choices, and the slider that moves it"""
    t=open(M+'decalselect.menu',encoding='latin1').read().replace('\r\n','\n')
    head=t[:t.index('\t\t//------------------\n\t\t// \t  INFO PANEL')]; foot=t[t.index('\t\t//------------------\n\t\t// \t   FOOTER'):]
    head=head.replace('DecalSelectMenu','TitanPaintSelectMenu',1); assert 'TitanPaintSelectMenu' in head and 'MenuPanel' in head
    def el(name,ctl,sub='',**k): return '\t\t%s\n\t\t{\n\t\t\tControlName\t\t\t\t%s\n'%(name,ctl)+''.join('\t\t\t%s%s%s\n'%(a,'\t'*max(1,6-len(a)//4),v if re.fullmatch(r'[\w-]+',str(v)) else '"%s"'%v) for a,v in k.items())+sub+'\t\t}\n\n'
    def label(name,x,y,w,h,font,color,text,cls=None,align='north-west',**k):
        d=dict(classname=cls) if cls else {}
        return el(name,'Label',**d,xpos='c%d'%x,ypos='c%d'%y,wide=w,tall=h,zpos=8,visible=1,font=font,fgcolor_override=color,labelText=text,textAlignment=align,**k)
    b=el('ImgPaintPortrait','ImagePanel',classname='TitanPaintPortrait',xpos='c-344',ypos='c-141',wide=268,tall=315,zpos=8,image='../ui/menu/pilotbots_paint/atlas_none',visible=1,scaleImage=1)
    N=COLS*ROWS; assert n%COLS==0 and n>N
    for i in range(N):
        c,r=i%COLS,i//COLS; at=lambda c,r:'BtnPaint%d'%(r*COLS+c%COLS)
        b+=el('BtnPaint%d'%i,'BaseModHybridButton',InheritProperties='TitanDecalButton',classname='TitanPaintSelectClass',scriptID=i,xpos='c%d'%(-64+c*62),ypos='c%d'%(-139+r*62),zpos=200,
            navUp=at(c,r-1) if r else 'SldPaint',navDown=at(c,r+1) if r<ROWS-1 else 'SldPaint',navLeft=at(c-1,r),navRight=at(c+1,r),**({'tabPosition':1} if i==0 else {}))
    # the game's slider works on a setting; this one is only used by the private match menu, which sets it when it opens
    sub="""\t\t\tBtnDropButton
\t\t\t{
\t\t\t\tControlName				BaseModHybridButton
\t\t\t\tchildGroupNormal		WideButtonNormalGroup
\t\t\t\tchildGroupFocused		WideButtonFocusGroup
\t\t\t\tclip 					0
\t\t\t\twide					180
\t\t\t\ttall					20
\t\t\t\tautoResize				1
\t\t\t\tpinCorner				0
\t\t\t\tvisible					1
\t\t\t\tenabled					1
\t\t\t\tlabelText				""
\t\t\t\tstyle					LeftDialogButton
\t\t\t\tcommand					""
\t\t\t}
\t\t\tPrgValue
\t\t\t{
\t\t\t\tControlName				ContinuousProgressBar
\t\t\t\tzpos					5
\t\t\t\twide					176
\t\t\t\ttall					8
\t\t\t\tvisible					1
\t\t\t\tenabled					1
\t\t\t}
"""
    b+=el('SldPaint','SliderControl',sub,InheritProperties='SliderControl',classname='TitanPaintSlider',xpos='c-64',ypos='c114',zpos=200,wide=180,navUp='BtnPaint%d'%(N-COLS),navDown='BtnPaint0',conCommand='pm_titan_rebuild',minValue=0,maxValue=n//COLS-ROWS,stepSize=1,inverseFill=0)
    X=154; W=190
    b+=label('LblMenuTitle',X,-140,W,30,'EditLoadoutInfoItemName','204 234 255 255','Titan paint',allcaps=1,align='west')
    b+=label('LblPaintName',X,-88,W,40,'EditLoadoutInfoItemName','204 234 255 255','No paint','TitanPaintName',align='west',allcaps=1)
    b+=label('LblPaintInUse',X,-32,W,16,'DecalReqFont','230 161 23 255','In use','TitanPaintInUse')
    b+=label('LblPaintDesc',X,-10,W,150,'DecalDescFont','150 180 190 255','Paint for the armor of this loadout\'s Titan. In a match it can\'t be changed: call the Titan of another loadout for its paint.',wrap=1)
    return head.replace('decalselect.menu','titanpaintselect.menu',1)+b+foot
