* ss_consulta_teste.prg
* Teste de leitura a Seguranca Social: consultar contratos e consultar comunicacoes.
* Nao regista vinculos. Segue os exemplos e o WSDL publicados na PSI.
*
* Contratos  POST https://app.seg-social.pt:443/ws/contrato/v1/contratos
*   1. pesquisaContratos   SOAPAction vazio. Devolve <chave>.
*   2. getDadosContratos   SOAPAction vazio. A chave vai no segundo pedido.
*   WS-Addressing por omissao desligado: os exemplos oficiais de sucesso vao com Header vazio.
*   Com lUsarWsa = .T. a Action fica:
*     http://interfaces.webservice.contrato.segsocial.pt/ContratoSEI/pesquisaContratos
*     http://interfaces.webservice.contrato.segsocial.pt/ContratoSEI/getDadosContratos
*
* Comunicacoes  POST https://app.seg-social.pt:443/ws/contrato/v1/obterComunicacoes
*   SOAPAction "http://interfaces.webservice.contrato.segsocial.pt#ObterComunicacoes"
*
* Preencher cNissEe e cPassword e correr: DO ss_consulta_teste
* cPassword e a palavra-passe da adesao a Plataforma de Servicos de Interoperabilidade.
* As respostas ficam em ss_consulta_saida\, junto ao directorio corrente.

cNissEe    = "00000000000"
cPassword  = "PALAVRA_PASSE_PSI"
cNissTrab  = ""
dInicio    = DATE() - 31
dFim       = DATE()
lProducao  = .T.
lUsarWsa   = .F.
lDireto    = .F.
nTentativas = 6
nEspera     = 5

IF lProducao
   cHost = "https://app.seg-social.pt:443"
ELSE
   cHost = "https://extservices.seg-social.pt:443"
ENDIF

cUrlContratos    = cHost + "/ws/contrato/v1/contratos"
cUrlComunicacoes = cHost + "/ws/contrato/v1/obterComunicacoes"
cPasta           = FULLPATH("ss_consulta_saida")
IF NOT DIRECTORY(cPasta)
   MKDIR (cPasta)
ENDIF
cPasta           = ADDBS(cPasta)
cResumo          = cPasta + "resumo.txt"
IF FILE(cResumo)
   DELETE FILE (cResumo)
ENDIF

DO SsTeste WITH cNissEe, cPassword, cNissTrab, dInicio, dFim, ;
   cUrlContratos, cUrlComunicacoes, lUsarWsa, lDireto, nTentativas, nEspera
RETURN


PROCEDURE SsTeste
LPARAMETERS tcNiss, tcPass, tcNissTrab, tdInicio, tdFim, ;
   tcUrlContratos, tcUrlComunicacoes, tlWsa, tlDireto, tnTentativas, tnEspera
LOCAL cInicio, cFim, cChave

IF EMPTY(tcNiss) OR tcNiss = "00000000000" OR EMPTY(tcPass) OR tcPass = "PALAVRA_PASSE_PSI"
   SsLog("Preencha cNissEe e cPassword no inicio de ss_consulta_teste.prg.")
   RETURN
ENDIF
IF tdFim < tdInicio
   SsLog("A data fim tem de ser igual ou posterior a data inicio.")
   RETURN
ENDIF

cInicio = IsoData(tdInicio)
cFim    = IsoData(tdFim)

SsLog("Host de contratos: " + tcUrlContratos)
SsLog("Host de comunicacoes: " + tcUrlComunicacoes)
SsLog("Periodo " + cInicio + " a " + cFim)
SsLog("")

ConsultaComunicacoes(tcUrlComunicacoes, tcNiss, tcPass, tcNissTrab, tlWsa, tlDireto)
SsLog("")
cChave = PesquisaContratos(tcUrlContratos, tcNiss, tcPass, tcNissTrab, cInicio, cFim, tlWsa, tlDireto)
IF NOT EMPTY(cChave)
   GetDadosContratos(tcUrlContratos, tcNiss, tcPass, cChave, tlWsa, tlDireto, tnTentativas, tnEspera)
ENDIF
SsLog("")
SsLog("Ficheiros em " + cPasta)
ENDPROC


PROCEDURE ConsultaComunicacoes
LPARAMETERS tcUrl, tcNiss, tcPass, tcNissTrab, tlWsa, tlDireto
LOCAL cBody, cXml, nHttp, cResp, cAction, loXml, loNos, n, loNo, cTipo

cAction = "http://interfaces.webservice.contrato.segsocial.pt#ObterComunicacoes"
cBody = "<vo:obterComunicacoes>" + NosNiss(tcNissTrab, "list-niss-trabalhador") + "</vo:obterComunicacoes>"
cXml = EnvelopeSs(cBody, IIF(tlWsa, cAction, ""), tcUrl, tlWsa)

SsLog("--- Consultar comunicacoes ---")
IF NOT SsPost(tcUrl, cAction, cXml, tcNiss, tcPass, tlDireto, ;
      cPasta + "comunicacoes_pedido.xml", cPasta + "comunicacoes_resposta.xml", @nHttp, @cResp)
   RETURN
ENDIF

loXml = XmlDoc(cResp)
IF VARTYPE(loXml) <> "O"
   SsLog("A resposta nao e XML. HTTP " + ALLTRIM(STR(nHttp)) + ". Ver comunicacoes_resposta.xml.")
   RETURN
ENDIF

SsLog("codigo-resultado " + NoTexto(loXml, "codigo-resultado") + " " + NoTexto(loXml, "mensagens-erro"))
SsLog(FaultTexto(loXml))

loNos = loXml.selectNodes("//*[local-name()='comunicacao']")
SsLog("Comunicacoes: " + ALLTRIM(STR(loNos.Length)))
FOR n = 0 TO loNos.Length - 1
   loNo = loNos.item(n)
   cTipo = Filho(loNo, "tipoComunicacao")
   DO CASE
   CASE cTipo = "0"
      cTipo = "a processar"
   CASE cTipo = "1"
      cTipo = "nao aceite"
   ENDCASE
   SsLog("  " + Filho(loNo, "nissTrabalhador") + " " + Filho(loNo, "nomeTrabalhador") + ;
      " | " + cTipo + ;
      " | comunicada " + Filho(loNo, "dataComunicacao") + ;
      " | inicio " + Filho(loNo, "inicioContrato") + ;
      " | " + Filho(loNo, "motivo"))
ENDFOR
ENDPROC


PROCEDURE PesquisaContratos
LPARAMETERS tcUrl, tcNiss, tcPass, tcNissTrab, tcInicio, tcFim, tlWsa, tlDireto
LOCAL cTrabalhadores, cBody, cXml, nHttp, cResp, loXml, cChave, cAction

cTrabalhadores = NosNiss(tcNissTrab, "trabalhadores")
cBody = "<vo:pesquisaContratos>" + ;
   "<data-inicio>" + tcInicio + "</data-inicio>" + ;
   "<data-fim>" + tcFim + "</data-fim>" + ;
   cTrabalhadores + ;
   "</vo:pesquisaContratos>"
cAction = "http://interfaces.webservice.contrato.segsocial.pt/ContratoSEI/pesquisaContratos"
cXml = EnvelopeSs(cBody, IIF(tlWsa, cAction, ""), tcUrl, tlWsa)

SsLog("--- Consultar contratos: pesquisaContratos ---")
IF NOT SsPost(tcUrl, "", cXml, tcNiss, tcPass, tlDireto, ;
      cPasta + "contratos_pesquisa_pedido.xml", cPasta + "contratos_pesquisa_resposta.xml", @nHttp, @cResp)
   RETURN ""
ENDIF

loXml = XmlDoc(cResp)
IF VARTYPE(loXml) <> "O"
   SsLog("A resposta nao e XML. HTTP " + ALLTRIM(STR(nHttp)) + ". Ver contratos_pesquisa_resposta.xml.")
   RETURN ""
ENDIF

cChave = NoTexto(loXml, "chave")
SsLog("chave " + cChave)
SsLog(FaultTexto(loXml))
RETURN cChave
ENDPROC


PROCEDURE GetDadosContratos
LPARAMETERS tcUrl, tcNiss, tcPass, tcChave, tlWsa, tlDireto, tnTentativas, tnEspera
LOCAL nTry, cBody, cXml, nHttp, cResp, loXml, cCodigo, cMsg, cAction, loNos, n, loNo

cAction = "http://interfaces.webservice.contrato.segsocial.pt/ContratoSEI/getDadosContratos"
cBody = "<vo:getDadosContratos><chave>" + XmlEsc(tcChave) + "</chave></vo:getDadosContratos>"
cXml = EnvelopeSs(cBody, IIF(tlWsa, cAction, ""), tcUrl, tlWsa)

SsLog("--- Consultar contratos: getDadosContratos ---")
FOR nTry = 1 TO tnTentativas
   IF NOT SsPost(tcUrl, "", cXml, tcNiss, tcPass, tlDireto, ;
         cPasta + "contratos_dados_pedido.xml", cPasta + "contratos_dados_resposta.xml", @nHttp, @cResp)
      RETURN
   ENDIF

   loXml = XmlDoc(cResp)
   IF VARTYPE(loXml) <> "O"
      SsLog("A resposta nao e XML. HTTP " + ALLTRIM(STR(nHttp)) + ". Ver contratos_dados_resposta.xml.")
      RETURN
   ENDIF

   cCodigo = NoTexto(loXml, "codigo-resultado")
   cMsg = NoTexto(loXml, "mensagens-erro")
   SsLog("Tentativa " + ALLTRIM(STR(nTry)) + " codigo-resultado " + cCodigo + " " + cMsg)
   SsLog(FaultTexto(loXml))

   IF "processado" $ LOWER(cMsg)
      IF nTry < tnTentativas
         SsLog("O pedido ainda esta em processamento. Nova leitura dentro de " + ALLTRIM(STR(tnEspera)) + " s.")
         INKEY(tnEspera)
         LOOP
      ENDIF
   ENDIF
   EXIT
ENDFOR

IF VARTYPE(loXml) <> "O"
   RETURN
ENDIF

IF NOT EMPTY(NoTexto(loXml, "nome-ficheiro"))
   SsLog("A Seguranca Social devolveu ficheiro " + NoTexto(loXml, "nome-ficheiro") + " (500 ou mais contratos).")
   SsLog("O corpo completo esta em contratos_dados_resposta.xml.")
   RETURN
ENDIF

loNos = loXml.selectNodes("//*[local-name()='contrato']")
SsLog("Contratos: " + ALLTRIM(STR(loNos.Length)))
FOR n = 0 TO loNos.Length - 1
   loNo = loNos.item(n)
   SsLog("  " + Filho(loNo, "niss-trabalhador") + " " + Filho(loNo, "nome-trabalhador") + ;
      " | " + Filho(loNo, "modalidade-contrato") + ;
      " | " + Filho(loNo, "inicio-contrato") + " a " + Filho(loNo, "fim-contrato") + ;
      " | " + Filho(loNo, "profissao") + ;
      " | base " + Filho(loNo, "remuneracao-base"))
ENDFOR
ENDPROC


FUNCTION SsPost
LPARAMETERS tcUrl, tcSoapAction, tcXml, tcNiss, tcPass, tlDireto, tcPedido, tcResposta, tnHttp, tcResp
LOCAL loHttp, loErr, cHeaders, lOk
tnHttp = 0
tcResp = ""
lOk = .F.
STRTOFILE(tcXml, tcPedido)

TRY
   loHttp = CREATEOBJECT("WinHttp.WinHttpRequest.5.1")
   IF tlDireto
      loHttp.SetProxy(1)
   ENDIF
   loHttp.Open("POST", tcUrl, .F.)
   loHttp.SetTimeouts(10000, 20000, 30000, 120000)
   loHttp.SetRequestHeader("Content-Type", "text/xml; charset=utf-8")
   loHttp.SetRequestHeader("Accept", "text/xml, application/soap+xml, multipart/related")
   IF EMPTY(tcSoapAction)
      loHttp.SetRequestHeader("SOAPAction", '""')
   ELSE
      loHttp.SetRequestHeader("SOAPAction", '"' + tcSoapAction + '"')
   ENDIF
   loHttp.SetRequestHeader("Authorization", "Basic " + ParaBase64(ALLTRIM(tcNiss) + ":" + tcPass))
   loHttp.Send(Utf8SemBom(tcXml))
   tnHttp = loHttp.Status
   tcResp = loHttp.ResponseText
   cHeaders = loHttp.GetAllResponseHeaders()
   lOk = .T.
   IF "multipart" $ LOWER(cHeaders)
      GravaBinario(STRTRAN(tcResposta, ".xml", ".bin"), loHttp.ResponseBody)
   ENDIF
CATCH TO loErr
   tcResp = loErr.Message
   cHeaders = ""
ENDTRY

STRTOFILE(tcResp, tcResposta)
IF NOT EMPTY(cHeaders)
   STRTOFILE(cHeaders, STRTRAN(tcResposta, ".xml", "_cabecalhos.txt"))
ENDIF

IF lOk
   SsLog("HTTP " + ALLTRIM(STR(tnHttp)) + " " + tcUrl)
ELSE
   SsLog("Sem resposta HTTP de " + tcUrl)
   SsLog(tcResp)
ENDIF
RETURN lOk
ENDFUNC


FUNCTION EnvelopeSs
LPARAMETERS tcBody, tcWsaAction, tcTo, tlWsa
LOCAL cHeader, cId
IF tlWsa
   cId = "uuid:" + SUBSTR(SYS(2015), 2) + "-" + ALLTRIM(STR(INT(SECONDS() * 1000), 10))
   cHeader = "<soapenv:Header>" + ;
      '<wsa:Action soapenv:mustUnderstand="1">' + XmlEsc(tcWsaAction) + "</wsa:Action>" + ;
      '<wsa:To soapenv:mustUnderstand="1">' + XmlEsc(tcTo) + "</wsa:To>" + ;
      '<wsa:MessageID soapenv:mustUnderstand="1">' + XmlEsc(cId) + "</wsa:MessageID>" + ;
      '<wsa:ReplyTo soapenv:mustUnderstand="1">' + ;
      "<wsa:Address>http://www.w3.org/2005/08/addressing/anonymous</wsa:Address>" + ;
      "</wsa:ReplyTo></soapenv:Header>"
ELSE
   cHeader = "<soapenv:Header/>"
ENDIF
RETURN '<soapenv:Envelope xmlns:soapenv="http://schemas.xmlsoap.org/soap/envelope/" ' + ;
   'xmlns:vo="http://vo.webservice.contrato.segsocial.pt" ' + ;
   'xmlns:wsa="http://www.w3.org/2005/08/addressing">' + ;
   cHeader + "<soapenv:Body>" + tcBody + "</soapenv:Body></soapenv:Envelope>"
ENDFUNC


FUNCTION NosNiss
LPARAMETERS tcLista, tcContentor
LOCAL n, cItem, cOut, cLista
cLista = STRTRAN(CHRTRAN(tcLista, ",", ";"), " ", "")
cOut = ""
FOR n = 1 TO MAX(GETWORDCOUNT(cLista, ";"), 1)
   cItem = ALLTRIM(GETWORDNUM(cLista, n, ";"))
   IF NOT EMPTY(cItem)
      cOut = cOut + "<niss-trabalhador>" + XmlEsc(cItem) + "</niss-trabalhador>"
   ENDIF
ENDFOR
IF EMPTY(cOut)
   RETURN ""
ENDIF
RETURN "<" + tcContentor + ">" + cOut + "</" + tcContentor + ">"
ENDFUNC


FUNCTION ParaBase64
LPARAMETERS tcTexto
LOCAL loXml, loNode, c
loXml = CREATEOBJECT("MSXML2.DOMDocument.6.0")
loNode = loXml.createElement("b64")
loNode.dataType = "bin.base64"
loNode.nodeTypedValue = CREATEBINARY(tcTexto)
c = loNode.text
c = STRTRAN(c, CHR(13), "")
c = STRTRAN(c, CHR(10), "")
c = STRTRAN(c, " ", "")
RETURN c
ENDFUNC


PROCEDURE GravaBinario
LPARAMETERS tcFicheiro, tvBytes
LOCAL loStream
loStream = CREATEOBJECT("ADODB.Stream")
loStream.Type = 1
loStream.Open()
loStream.Write(tvBytes)
loStream.SaveToFile(tcFicheiro, 2)
loStream.Close()
ENDPROC


FUNCTION Utf8SemBom
LPARAMETERS tcTexto
LOCAL loStream, vBytes
loStream = CREATEOBJECT("ADODB.Stream")
loStream.Type = 2
loStream.Charset = "utf-8"
loStream.Open()
loStream.WriteText(tcTexto)
loStream.Position = 0
loStream.Type = 1
loStream.Position = 3
vBytes = loStream.Read()
loStream.Close()
RETURN vBytes
ENDFUNC


FUNCTION XmlDoc
LPARAMETERS tcXml
LOCAL loXml
loXml = CREATEOBJECT("MSXML2.DOMDocument.6.0")
loXml.async = .F.
loXml.setProperty("SelectionLanguage", "XPath")
IF loXml.loadXML(tcXml)
   RETURN loXml
ENDIF
RETURN .NULL.
ENDFUNC


FUNCTION NoTexto
LPARAMETERS toXml, tcNome
LOCAL loNo
loNo = toXml.selectSingleNode("//*[local-name()='" + tcNome + "']")
IF VARTYPE(loNo) = "O"
   RETURN ALLTRIM(NVL(loNo.text, ""))
ENDIF
RETURN ""
ENDFUNC


FUNCTION Filho
LPARAMETERS toNo, tcNome
LOCAL loNo
loNo = toNo.selectSingleNode("./*[local-name()='" + tcNome + "']")
IF VARTYPE(loNo) = "O"
   RETURN ALLTRIM(NVL(loNo.text, ""))
ENDIF
RETURN ""
ENDFUNC


FUNCTION FaultTexto
LPARAMETERS toXml
LOCAL cFault
cFault = NoTexto(toXml, "faultstring")
IF EMPTY(cFault)
   RETURN ""
ENDIF
RETURN "SOAP Fault: " + cFault
ENDFUNC


FUNCTION XmlEsc
LPARAMETERS tcTexto
tcTexto = STRTRAN(tcTexto, "&", "&amp;")
tcTexto = STRTRAN(tcTexto, "<", "&lt;")
tcTexto = STRTRAN(tcTexto, ">", "&gt;")
RETURN tcTexto
ENDFUNC


FUNCTION IsoData
LPARAMETERS tdData
LOCAL c
c = DTOC(tdData, 1)
RETURN LEFT(c, 4) + "-" + SUBSTR(c, 5, 2) + "-" + RIGHT(c, 2)
ENDFUNC


* SsLog e nao Log: LOG() e a funcao nativa do VFP (logaritmo) e rejeita texto com o erro 11.
PROCEDURE SsLog
LPARAMETERS tcLinha
? tcLinha
STRTOFILE(tcLinha + CHR(13) + CHR(10), cResumo, .T.)
ENDPROC
