&& Atualização de descontos em documentos não faturados
&& O desconto de u_clidesc.desconto está em cêntimos de euro.
&& Preço unitário após desconto: bi.edebito = bi.u_puiviliq - desconto/100
&& Total da linha: bi.ettdeb = bi.qtt * bi.edebito
&& bi.bistamp identifica a linha. bi.bostamp identifica o dossier a totalizar.

&& Filtro de documentos
Create Cursor xVars ( no N(5), tipo c(1), Nome c(40), Pict c(100), lOrdem N(10), nValor N(18,5), cValor c(250), lValor l, dValor d, tBval M )

Select xVars
Append Blank
Replace xVars.no With 1
Replace xVars.tipo With "D"
Replace xVars.Nome With "Data Inicial"
Replace xVars.Pict With ""
Replace xVars.lOrdem With 1
Replace xVars.dValor With Date()

Select xVars
Append Blank
Replace xVars.no With 2
Replace xVars.tipo With "D"
Replace xVars.Nome With "Data Final"
Replace xVars.Pict With ""
Replace xVars.lOrdem With 2
Replace xVars.dValor With Date()

mCtrl = .T.
m.Escolheu = .F.
m.mCaption = "Dados para análise de prémios de vendedores."

Do While mCtrl
	Docomando("do form usqlvar with 'xvars',m.mCaption,.F.")

	If !m.Escolheu
		Mensagem('Operação interrompida!','Directa')
		Return
	Else
		Select xVars
		Locate
		mDataI=xVars.dValor
		Select xVars
		Skip
		mDataF=xVars.dValor
	Endif

	msg(astr(mDataI))
	msg(astr(mDataF))

	If Datavazia(mDataI) Or Datavazia(mDataF) Or mDataI>mDataF
		Mensagem('Datas inválidas','Directa')
		Loop
	Endif
	mCtrl = .F.
EndDo

&& Consulta de registos por atualizar.
&& /100.0 evita a divisão inteira do SQL Server quando desconto é inteiro:
&& 15 cêntimos têm de valer 0,15 e não 0.
Text To biSel TextMerge NoShow

	SELECT bi.bistamp, bi.bostamp, CAST(1 AS BIT) pick,
		bi.nmdos+' nº '+CONVERT(VARCHAR,bi.obrano) documento,
		bi.dataobra, cl.nome, RTRIM(bi.ref)+' - '+RTRIM(bi.design) artigo, bi.qtt,
		bi.edebito, bi.ettdeb, bi.u_puiviliq, u_clidesc.desconto,
		ROUND(bi.u_puiviliq - u_clidesc.desconto/100.0, 6) pnovo,
		ROUND(bi.qtt * ROUND(bi.u_puiviliq - u_clidesc.desconto/100.0, 6), 2) tnovo
	FROM cl (NOLOCK) INNER JOIN u_clidesc (NOLOCK) ON cl.no=u_clidesc.no AND cl.estab=u_clidesc.estab
		INNER JOIN bi (NOLOCK) ON cl.no=bi.no AND cl.estab=bi.estab AND u_clidesc.ref=bi.ref
			AND bi.dataobra BETWEEN '<<Dtosql(mDataI)>>' AND '<<Dtosql(mDataF)>>'
	WHERE ABS(bi.u_puiviliq - bi.edebito - u_clidesc.desconto/100.0) > 0.0000001
	ORDER BY cl.nome,bi.ref,bi.dataobra,bi.obrano

EndText
If !U_sqlexec(biSel,[crsDossDesc])
	Mensagem('Ocorreu um erro a consultar os dossiers com descontos','Directa')
	Return
Else
	If Reccount([crsDossDesc])=0
		Mensagem('Sem dossiers com descontos para atualizar','Directa')
		Return
	EndIf
Endif

&& Lista e seleção de registos a atualizar
Select crsDossDesc
=CURSORSETPROP('Buffering',5,[crsDossDesc])
DECLARE list_tit(12),list_cam(12),list_tam(12),list_pic(12),list_ronly(12),list_rot(12)

list_tit(1)="Seleção"
list_tit(2)="Documento"
list_tit(3)="Data"
list_tit(4)="Cliente"
list_tit(5)="Artigo"
list_tit(6)="Quantidade"
list_tit(7)="P.Unit"
list_tit(8)="Total"
list_tit(9)="P.Liq."
list_tit(10)="Desconto"
list_tit(11)="P.Novo"
list_tit(12)="Tot.Novo"

list_cam(1)="crsDossDesc.pick"
list_cam(2)="crsDossDesc.documento"
list_cam(3)="crsDossDesc.dataobra"
list_cam(4)="crsDossDesc.nome"
list_cam(5)="crsDossDesc.artigo"
list_cam(6)="crsDossDesc.qtt"
list_cam(7)="crsDossDesc.edebito"
list_cam(8)="crsDossDesc.ettdeb"
list_cam(9)="crsDossDesc.u_puiviliq"
list_cam(10)="crsDossDesc.desconto"
list_cam(11)="crsDossDesc.pnovo"
list_cam(12)="crsDossDesc.tnovo"

list_ronly=.T.
list_ronly(1)=.F.

list_pic=""
list_pic(1)="LOGIC"
list_pic(6)="999 999.99"
list_pic(7)="999 999.99"
list_pic(8)="999 999.99"
list_pic(9)="999 999.99"
list_pic(10)="999"
list_pic(11)="999 999.99"
list_pic(12)="999 999.99"

list_tam=8*12
list_tam(2)=8*30
list_tam(4)=8*60
list_tam(5)=8*60

m.escolheu=.F.
Browlist('Linhas de dossiers com desconto por atualizar ('+Astr(mDataI)+' - '+Astr(mDataF)+')', ;
	'crsDossDesc','listDossDesc',.T.,.F.,.F.,.T.,.F.,'',.T.)

If !m.escolheu
	Fecha([crsDossDesc])
	Mensagem('Operação interrompida!','Directa')
	Return
Endif

Select crsDossDesc
Count To m.nSel For crsDossDesc.pick
If m.nSel=0
	Fecha([crsDossDesc])
	Mensagem('Não selecionou linhas para atualizar','Directa')
	Return
Endif

&& A mesma linha pode aparecer duas vezes se u_clidesc tiver mais do que um
&& desconto para o mesmo cliente, estabelecimento e artigo. Nesse caso não
&& se escolhe um escalão ao acaso.
Select bistamp, Count(*) As nlin ;
	From crsDossDesc ;
	Where pick ;
	Group By bistamp ;
	Having Count(*)>1 ;
	Into Cursor crsDup

Create Cursor crsBoAtu (bostamp C(25), documento C(100))

m.nAtu=0
m.nErr=0
m.nDup=0
m.nNeg=0

Select crsDossDesc
Scan For crsDossDesc.pick
	m.cBistamp=Strtran(Alltrim(crsDossDesc.bistamp), "'", "")
	m.cBostamp=Strtran(Alltrim(crsDossDesc.bostamp), "'", "")
	m.cDoc=Alltrim(crsDossDesc.documento)

	Select crsDup
	Locate For Alltrim(crsDup.bistamp)==m.cBistamp
	m.lDup=Found()
	Select crsDossDesc
	If m.lDup
		m.nDup=m.nDup+1
		Loop
	Endif

	If Isnull(crsDossDesc.pnovo) Or Isnull(crsDossDesc.tnovo) Or crsDossDesc.pnovo<0
		m.nNeg=m.nNeg+1
		Loop
	Endif

	m.nEdebito=crsDossDesc.pnovo
	m.nEttdeb=crsDossDesc.tnovo

	&& debito, ttdeb e ttmoeda mantêm a proporção já gravada na linha,
	&& para o documento em moeda estrangeira acompanhar o valor em euros.
	&& Quando o preço antigo é zero, o valor em euros passa também para a moeda do documento.
	Text To m.cUpd TextMerge NoShow
		UPDATE bi SET
			debito = CASE
				WHEN bi.edebito <> 0 THEN ROUND(bi.debito * (<<ActDescNum(m.nEdebito,6)>> / NULLIF(bi.edebito,0)), 6)
				WHEN bi.debito = 0 THEN <<ActDescNum(m.nEdebito,6)>>
				ELSE bi.debito END,
			ttdeb = CASE
				WHEN bi.ettdeb <> 0 THEN ROUND(bi.ttdeb * (<<ActDescNum(m.nEttdeb,2)>> / NULLIF(bi.ettdeb,0)), 2)
				WHEN bi.ttdeb = 0 THEN <<ActDescNum(m.nEttdeb,2)>>
				ELSE bi.ttdeb END,
			ttmoeda = CASE
				WHEN bi.ettdeb <> 0 THEN ROUND(bi.ttmoeda * (<<ActDescNum(m.nEttdeb,2)>> / NULLIF(bi.ettdeb,0)), 2)
				ELSE bi.ttmoeda END,
			edebito = <<ActDescNum(m.nEdebito,6)>>,
			ettdeb = <<ActDescNum(m.nEttdeb,2)>>,
			usrdata = GETDATE()
		WHERE bi.bistamp = '<<m.cBistamp>>'
	EndText

	If !U_sqlexec(m.cUpd,[crsUpd])
		m.nErr=m.nErr+1
		If Used("crsUpd")
			Fecha([crsUpd])
		Endif
		Select crsDossDesc
		Loop
	Endif
	If Used("crsUpd")
		Fecha([crsUpd])
	Endif

	m.nAtu=m.nAtu+1
	Select crsBoAtu
	Locate For Alltrim(crsBoAtu.bostamp)==m.cBostamp
	If !Found()
		Append Blank
		Replace crsBoAtu.bostamp With m.cBostamp
		Replace crsBoAtu.documento With m.cDoc
	Endif
	Select crsDossDesc
Endscan

&& Recalcula o cabeçalho de cada dossier tocado, no preço real (sufixo 2):
&& eboN2_bins / eboN2_iva e etotaldeb = soma das bases + IVA.
&& O preço indicativo (eboN1_* e bo.etotal) mantém-se.
&& Zonas de IVA 1 a 6 ficam em BO; 7 a 9 ficam em BO2.
Local Array aDescEb[9], aDescB[9], aDescEi[9], aDescI[9]
Local Array aDescTx[9], aDescMs[9], aDescEiR[9], aDescIR[9]
m.nDocs=0
m.nErrCab=0
m.cFalhou=""
m.lBo2Existe=.T.
m.lMoedaZona=.T.

Select crsBoAtu
Scan
	m.cBostamp=Strtran(Alltrim(crsBoAtu.bostamp), "'", "")
	m.cDoc=Alltrim(crsBoAtu.documento)
	If Empty(m.cBostamp)
		m.nErrCab=m.nErrCab+1
		Loop
	Endif

	Text To m.cZonas TextMerge NoShow
		SELECT ISNULL(bi.tabiva,0) tabiva, ISNULL(bi.ivaincl,0) ivaincl, ISNULL(bi.iva,0) iva,
			ISNULL(SUM(bi.ettdeb),0) ettdeb, ISNULL(SUM(bi.ttdeb),0) ttdeb
		FROM bi (NOLOCK)
		WHERE bi.bostamp = '<<m.cBostamp>>'
		GROUP BY ISNULL(bi.tabiva,0), ISNULL(bi.ivaincl,0), ISNULL(bi.iva,0)
	EndText
	If !U_sqlexec(m.cZonas,[crsZonas])
		m.nErrCab=m.nErrCab+1
		m.cFalhou=m.cFalhou+" "+m.cDoc
		Select crsBoAtu
		Loop
	Endif

	For m.nZ=1 To 9
		aDescEb(m.nZ)=0
		aDescB(m.nZ)=0
		aDescEi(m.nZ)=0
		aDescI(m.nZ)=0
		aDescEiR(m.nZ)=0
		aDescIR(m.nZ)=0
		aDescTx(m.nZ)=-1
		aDescMs(m.nZ)=.F.
	Endfor
	m.nExEuro=0
	m.nExMoeda=0

	Select crsZonas
	Scan
		m.nTab=crsZonas.tabiva
		m.nTaxa=crsZonas.iva
		If crsZonas.ivaincl And m.nTaxa<>0
			m.nBaseE=crsZonas.ettdeb/(1+m.nTaxa/100)
			m.nBaseM=crsZonas.ttdeb/(1+m.nTaxa/100)
		Else
			m.nBaseE=crsZonas.ettdeb
			m.nBaseM=crsZonas.ttdeb
		Endif

		If m.nTab>=1 And m.nTab<=9
			aDescEb(m.nTab)=aDescEb(m.nTab)+m.nBaseE
			aDescB(m.nTab)=aDescB(m.nTab)+m.nBaseM
			aDescEiR(m.nTab)=aDescEiR(m.nTab)+m.nBaseE*m.nTaxa/100
			aDescIR(m.nTab)=aDescIR(m.nTab)+m.nBaseM*m.nTaxa/100
			If aDescTx(m.nTab)<0
				aDescTx(m.nTab)=m.nTaxa
			Else
				If aDescTx(m.nTab)<>m.nTaxa
					aDescMs(m.nTab)=.T.
				Endif
			Endif
		Else
			If crsZonas.ivaincl Or m.nTaxa=0
				m.nExEuro=m.nExEuro+crsZonas.ettdeb
				m.nExMoeda=m.nExMoeda+crsZonas.ttdeb
			Else
				m.nExEuro=m.nExEuro+crsZonas.ettdeb*(1+m.nTaxa/100)
				m.nExMoeda=m.nExMoeda+crsZonas.ttdeb*(1+m.nTaxa/100)
			Endif
		Endif
	Endscan
	Fecha([crsZonas])

	m.nEtotal=0
	m.nTotal=0
	m.lZonaAlta=.F.
	For m.nZ=1 To 9
		aDescEb(m.nZ)=Round(aDescEb(m.nZ),2)
		aDescB(m.nZ)=Round(aDescB(m.nZ),2)
		If aDescMs(m.nZ)
			aDescEi(m.nZ)=Round(aDescEiR(m.nZ),2)
			aDescI(m.nZ)=Round(aDescIR(m.nZ),2)
		Else
			m.nTx=Iif(aDescTx(m.nZ)<0,0,aDescTx(m.nZ))
			aDescEi(m.nZ)=Round(aDescEb(m.nZ)*m.nTx/100,2)
			aDescI(m.nZ)=Round(aDescB(m.nZ)*m.nTx/100,2)
		Endif
		m.nEtotal=m.nEtotal+aDescEb(m.nZ)+aDescEi(m.nZ)
		m.nTotal=m.nTotal+aDescB(m.nZ)+aDescI(m.nZ)
		If m.nZ>=7 And (aDescEb(m.nZ)<>0 Or aDescEi(m.nZ)<>0 Or aDescB(m.nZ)<>0 Or aDescI(m.nZ)<>0)
			m.lZonaAlta=.T.
		Endif
	Endfor
	m.nEtotal=Round(m.nEtotal+m.nExEuro,2)
	m.nTotal=Round(m.nTotal+m.nExMoeda,2)

	&& Euros e total do dossier. etotaldeb é o total com IVA do preço real.
	m.cSql="UPDATE bo SET "
	For m.nZ=1 To 6
		m.cSql=m.cSql+"ebo"+Alltrim(Str(m.nZ))+"2_bins="+ActDescNum(aDescEb(m.nZ),2)+","
		m.cSql=m.cSql+"ebo"+Alltrim(Str(m.nZ))+"2_iva="+ActDescNum(aDescEi(m.nZ),2)+","
	Endfor
	m.cSql=m.cSql+"etotaldeb="+ActDescNum(m.nEtotal,2)+","
	m.cSql=m.cSql+"totaldeb="+ActDescNum(m.nTotal,2)+","
	m.cSql=m.cSql+"moetotal=CASE WHEN moetotal=0 THEN moetotal ELSE "+ActDescNum(m.nTotal,2)+" END,"
	m.cSql=m.cSql+"usrdata=GETDATE() WHERE bostamp='"+m.cBostamp+"'"

	If !U_sqlexec(m.cSql,[crsUpd])
		m.nErrCab=m.nErrCab+1
		m.cFalhou=m.cFalhou+" "+m.cDoc
		If Used("crsUpd")
			Fecha([crsUpd])
		Endif
		Select crsBoAtu
		Loop
	Endif
	If Used("crsUpd")
		Fecha([crsUpd])
	Endif

	&& Bases de IVA na moeda do documento (boN2_bins / boN2_iva).
	If m.lMoedaZona
		m.cSql="UPDATE bo SET "
		For m.nZ=1 To 6
			m.cSql=m.cSql+"bo"+Alltrim(Str(m.nZ))+"2_bins="+ActDescNum(aDescB(m.nZ),2)+","
			m.cSql=m.cSql+"bo"+Alltrim(Str(m.nZ))+"2_iva="+ActDescNum(aDescI(m.nZ),2)+","
		Endfor
		m.cSql=Left(m.cSql,Len(m.cSql)-1)+" WHERE bostamp='"+m.cBostamp+"'"
		If !U_sqlexec(m.cSql,[crsUpd])
			m.lMoedaZona=.F.
		Endif
		If Used("crsUpd")
			Fecha([crsUpd])
		Endif
	Endif

	If m.lBo2Existe
		m.cSql="UPDATE bo2 SET "
		For m.nZ=7 To 9
			m.cSql=m.cSql+"ebo"+Alltrim(Str(m.nZ))+"2_bins="+ActDescNum(aDescEb(m.nZ),2)+","
			m.cSql=m.cSql+"ebo"+Alltrim(Str(m.nZ))+"2_iva="+ActDescNum(aDescEi(m.nZ),2)+","
		Endfor
		m.cSql=Left(m.cSql,Len(m.cSql)-1)+",usrdata=GETDATE() WHERE bostamp='"+m.cBostamp+"'"
		If !U_sqlexec(m.cSql,[crsUpd])
			If Used("crsUpd")
				Fecha([crsUpd])
			Endif
			m.lBo2Existe=.F.
			If m.lZonaAlta
				m.nErrCab=m.nErrCab+1
				m.cFalhou=m.cFalhou+" "+m.cDoc
			Endif
		Else
			If Used("crsUpd")
				Fecha([crsUpd])
			Endif
		Endif
	Else
		If m.lZonaAlta
			m.nErrCab=m.nErrCab+1
			m.cFalhou=m.cFalhou+" "+m.cDoc
		Endif
	Endif

	m.nDocs=m.nDocs+1
	Select crsBoAtu
Endscan

m.cMsg="Linhas atualizadas: "+Astr(m.nAtu)+". Dossiers recalculados: "+Astr(m.nDocs)+"."
If m.nDup>0
	m.cMsg=m.cMsg+" Linhas ignoradas por desconto duplicado no cliente/artigo: "+Astr(m.nDup)+"."
Endif
If m.nNeg>0
	m.cMsg=m.cMsg+" Linhas ignoradas por preço negativo: "+Astr(m.nNeg)+"."
Endif
If m.nErr>0
	m.cMsg=m.cMsg+" Linhas com erro: "+Astr(m.nErr)+"."
Endif
If m.nErrCab>0
	m.cMsg=m.cMsg+" Cabeçalhos com erro:"+m.cFalhou
Endif
If !m.lMoedaZona
	m.cMsg=m.cMsg+" Bases de IVA na moeda do documento não foram atualizadas."
Endif
Mensagem(m.cMsg,'Directa')

Fecha([crsDossDesc])
If Used("crsDup")
	Fecha([crsDup])
Endif
If Used("crsBoAtu")
	Fecha([crsBoAtu])
Endif
If Used("crsZonas")
	Fecha([crsZonas])
Endif
If Used("crsUpd")
	Fecha([crsUpd])
Endif
Return

Function ActDescNum
	Lparameters tnValor, tnDec
	If Pcount()<2
		tnDec=2
	Endif
	Return Chrtran(Alltrim(Str(tnValor,18,tnDec)), ",","." )
EndFunc
