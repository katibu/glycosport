bplist00�_WebMainResource�	
_WebResourceTextEncodingName_WebResourceData_WebResourceMIMEType_WebResourceFrameName^WebResourceURLUutf-8O.�<!DOCTYPE html PUBLIC "-//W3C//DTD HTML 4.01//EN" "http://www.w3.org/TR/html4/strict.dtd">
<html>
<head>
  <meta http-equiv="Content-Type" content="text/html; charset=utf-8">
  <meta http-equiv="Content-Style-Type" content="text/css">
  <title></title>
  <meta name="Generator" content="Cocoa HTML Writer">
  <meta name="CocoaVersion" content="2685.6">
  <style type="text/css">
    p.p2 {margin: 0.0px 0.0px 12.0px 0.0px; font: 12.0px Times; -webkit-text-stroke: #000000}
    p.p3 {margin: 0.0px 0.0px 0.0px 0.0px; font: 12.0px Times; color: #6d6d6d; -webkit-text-stroke: #6d6d6d; min-height: 14.0px}
    li.li2 {margin: 0.0px 0.0px 12.0px 0.0px; font: 12.0px Times; -webkit-text-stroke: #000000}
    span.s1 {font-kerning: none}
    span.s2 {-webkit-text-stroke: 0px #000000}
    ul.ul1 {list-style-type: disc}
  </style>
</head>
<body>
<h1 style="margin: 0.0px 0.0px 16.1px 0.0px; font: 24.0px Times; -webkit-text-stroke: #000000"><span class="s1"><b>GarminMedtronicBridge</b></span></h1>
<p class="p2"><span class="s1"><b>Versió:</b> 0.1.0<br>
<b>Estat:</b> Fase de preparació</span></p>
<p class="p3"><span class="s1"></span><br></p>
<h1 style="margin: 0.0px 0.0px 16.1px 0.0px; font: 24.0px Times; -webkit-text-stroke: #000000"><span class="s1"><b>Objectiu</b></span></h1>
<p class="p2"><span class="s1">Desenvolupar una aplicació <b>Garmin Connect IQ</b> que permeti visualitzar les dades de glucosa procedents d'una <b>MiniMed 780G</b> directament al rellotge.</span></p>
<p class="p2"><span class="s1">L'objectiu principal és aconseguir una visualització <b>sense dependència d'Internet</b>, investigant la possibilitat d'una connexió Bluetooth Low Energy (BLE) directa o, si no és viable, mitjançant un pont local.</span></p>
<p class="p2"><span class="s1">El projecte és exclusivament de <b>lectura</b>.</span></p>
<p class="p3"><span class="s1"></span><br></p>
<h1 style="margin: 0.0px 0.0px 16.1px 0.0px; font: 24.0px Times; -webkit-text-stroke: #000000"><span class="s1"><b>Filosofia</b></span></h1>
<p class="p2"><span class="s1">Aquest projecte NO pretén modificar el funcionament de la bomba.</span></p>
<p class="p2"><span class="s1">Principis:</span></p>
<ul class="ul1">
  <li class="li2"><span class="s2"></span><span class="s1">només lectura</span></li>
  <li class="li2"><span class="s2"></span><span class="s1">cap administració d'insulina</span></li>
  <li class="li2"><span class="s2"></span><span class="s1">cap bolus</span></li>
  <li class="li2"><span class="s2"></span><span class="s1">cap basal temporal</span></li>
  <li class="li2"><span class="s2"></span><span class="s1">cap canvi de configuració</span></li>
  <li class="li2"><span class="s2"></span><span class="s1">cap escriptura sobre característiques BLE desconegudes</span></li>
  <li class="li2"><span class="s2"></span><span class="s1">prioritat absoluta a la seguretat</span></li>
</ul>
<p class="p2"><span class="s1">Abans d'implementar qualsevol funcionalitat:</span></p>
<blockquote style="margin: 0.0px 0.0px 12.0px 0.0px; font: 12.0px Times; -webkit-text-stroke: #000000"><span class="s1">Primer entendre.<br>
Després documentar.<br>
Finalment implementar.</span></blockquote>
<p class="p3"><span class="s1"></span><br></p>
<h1 style="margin: 0.0px 0.0px 16.1px 0.0px; font: 24.0px Times; -webkit-text-stroke: #000000"><span class="s1"><b>Arquitectura prevista</b></span></h1>
<h2 style="margin: 0.0px 0.0px 14.9px 0.0px; font: 18.0px Times; -webkit-text-stroke: #000000"><span class="s1"><b>Opció A</b></span></h2>
<p class="p2"><span class="s1">MiniMed 780G</span></p>
<p class="p2"><span class="s1">↓</span></p>
<p class="p2"><span class="s1">Bluetooth Low Energy</span></p>
<p class="p2"><span class="s1">↓</span></p>
<p class="p2"><span class="s1">Garmin Connect IQ</span></p>
<p class="p2"><span class="s1">↓</span></p>
<p class="p2"><span class="s1">Widget de glucosa</span></p>
<p class="p3"><span class="s1"></span><br></p>
<h2 style="margin: 0.0px 0.0px 14.9px 0.0px; font: 18.0px Times; -webkit-text-stroke: #000000"><span class="s1"><b>Opció B</b></span></h2>
<p class="p2"><span class="s1">MiniMed 780G</span></p>
<p class="p2"><span class="s1">↓</span></p>
<p class="p2"><span class="s1">MiniMed Mobile</span></p>
<p class="p2"><span class="s1">↓</span></p>
<p class="p2"><span class="s1">Pont local</span></p>
<p class="p2"><span class="s1">↓</span></p>
<p class="p2"><span class="s1">Garmin</span></p>
<p class="p3"><span class="s1"></span><br></p>
<h1 style="margin: 0.0px 0.0px 16.1px 0.0px; font: 24.0px Times; -webkit-text-stroke: #000000"><span class="s1"><b>Primera fase</b></span></h1>
<p class="p2"><span class="s1">Objectiu:</span></p>
<p class="p2"><span class="s1">Construir un escàner BLE.</span></p>
<p class="p2"><span class="s1">L'escàner només ha de:</span></p>
<ul class="ul1">
  <li class="li2"><span class="s2"></span><span class="s1">iniciar escaneig</span></li>
  <li class="li2"><span class="s2"></span><span class="s1">aturar escaneig</span></li>
  <li class="li2"><span class="s2"></span><span class="s1">mostrar dispositius</span></li>
  <li class="li2"><span class="s2"></span><span class="s1">mostrar RSSI</span></li>
  <li class="li2"><span class="s2"></span><span class="s1">mostrar UUID anunciats</span></li>
</ul>
<p class="p2"><span class="s1">NO ha de:</span></p>
<ul class="ul1">
  <li class="li2"><span class="s2"></span><span class="s1">emparellar</span></li>
  <li class="li2"><span class="s2"></span><span class="s1">connectar</span></li>
  <li class="li2"><span class="s2"></span><span class="s1">llegir característiques</span></li>
  <li class="li2"><span class="s2"></span><span class="s1">escriure característiques</span></li>
</ul>
<p class="p3"><span class="s1"></span><br></p>
<h1 style="margin: 0.0px 0.0px 16.1px 0.0px; font: 24.0px Times; -webkit-text-stroke: #000000"><span class="s1"><b>Segona fase</b></span></h1>
<p class="p2"><span class="s1">Analitzar si la bomba és visible.</span></p>
<p class="p2"><span class="s1">Determinar:</span></p>
<ul class="ul1">
  <li class="li2"><span class="s2"></span><span class="s1">serveis</span></li>
  <li class="li2"><span class="s2"></span><span class="s1">característiques</span></li>
  <li class="li2"><span class="s2"></span><span class="s1">tipus d'anuncis</span></li>
  <li class="li2"><span class="s2"></span><span class="s1">estabilitat</span></li>
</ul>
<p class="p3"><span class="s1"></span><br></p>
<h1 style="margin: 0.0px 0.0px 16.1px 0.0px; font: 24.0px Times; -webkit-text-stroke: #000000"><span class="s1"><b>Tercera fase</b></span></h1>
<p class="p2"><span class="s1">Avaluar si existeix un protocol accessible.</span></p>
<p class="p2"><span class="s1">Només si és segur.</span></p>
<p class="p3"><span class="s1"></span><br></p>
<h1 style="margin: 0.0px 0.0px 16.1px 0.0px; font: 24.0px Times; -webkit-text-stroke: #000000"><span class="s1"><b>Quarta fase</b></span></h1>
<p class="p2"><span class="s1">Crear un model intern:</span></p>
<p class="p2"><span class="s1">GlucoseReading</span></p>
<ul class="ul1">
  <li class="li2"><span class="s2"></span><span class="s1">glucosa</span></li>
  <li class="li2"><span class="s2"></span><span class="s1">tendència</span></li>
  <li class="li2"><span class="s2"></span><span class="s1">hora</span></li>
  <li class="li2"><span class="s2"></span><span class="s1">antiguitat</span></li>
  <li class="li2"><span class="s2"></span><span class="s1">qualitat</span></li>
</ul>
<p class="p3"><span class="s1"></span><br></p>
<h1 style="margin: 0.0px 0.0px 16.1px 0.0px; font: 24.0px Times; -webkit-text-stroke: #000000"><span class="s1"><b>Cinquena fase</b></span></h1>
<p class="p2"><span class="s1">Crear el widget Garmin.</span></p>
<p class="p2"><span class="s1">Mostrar:</span></p>
<ul class="ul1">
  <li class="li2"><span class="s2"></span><span class="s1">glucosa</span></li>
  <li class="li2"><span class="s2"></span><span class="s1">tendència</span></li>
  <li class="li2"><span class="s2"></span><span class="s1">antiguitat</span></li>
  <li class="li2"><span class="s2"></span><span class="s1">estat de connexió</span></li>
</ul>
<p class="p3"><span class="s1"></span><br></p>
<h1 style="margin: 0.0px 0.0px 16.1px 0.0px; font: 24.0px Times; -webkit-text-stroke: #000000"><span class="s1"><b>Tecnologia</b></span></h1>
<p class="p2"><span class="s1">macOS</span></p>
<p class="p2"><span class="s1">VSCodium</span></p>
<p class="p2"><span class="s1">Connect IQ SDK</span></p>
<p class="p2"><span class="s1">Monkey C</span></p>
<p class="p2"><span class="s1">Java</span></p>
<p class="p2"><span class="s1">Sense Git (de moment)</span></p>
<p class="p2"><span class="s1">Projecte completament local.</span></p>
<p class="p3"><span class="s1"></span><br></p>
<h1 style="margin: 0.0px 0.0px 16.1px 0.0px; font: 24.0px Times; -webkit-text-stroke: #000000"><span class="s1"><b>Estructura</b></span></h1>
<p class="p2"><span class="s1">GarminMedtronicBridge/</span></p>
<p class="p2"><span class="s1">docs/</span></p>
<p class="p2"><span class="s1">connectiq/</span></p>
<p class="p2"><span class="s1">tools/</span></p>
<p class="p2"><span class="s1">simulator/</span></p>
<p class="p2"><span class="s1">test-data/</span></p>
<p class="p2"><span class="s1">notes/</span></p>
<p class="p3"><span class="s1"></span><br></p>
<h1 style="margin: 0.0px 0.0px 16.1px 0.0px; font: 24.0px Times; -webkit-text-stroke: #000000"><span class="s1"><b>Convencions</b></span></h1>
<p class="p2"><span class="s1">Tot documentat.</span></p>
<p class="p2"><span class="s1">Cada decisió important queda registrada.</span></p>
<p class="p2"><span class="s1">Cap dada real es puja a Internet.</span></p>
<p class="p2"><span class="s1">No es versionen dades personals.</span></p>
<p class="p3"><span class="s1"></span><br></p>
<h1 style="margin: 0.0px 0.0px 16.1px 0.0px; font: 24.0px Times; -webkit-text-stroke: #000000"><span class="s1"><b>Roadmap</b></span></h1>
<h2 style="margin: 0.0px 0.0px 14.9px 0.0px; font: 18.0px Times; -webkit-text-stroke: #000000"><span class="s1"><b>0.1</b></span></h2>
<p class="p2"><span class="s1">Estructura del projecte</span></p>
<p class="p2"><span class="s1">Documentació</span></p>
<p class="p2"><span class="s1">Escàner BLE</span></p>
<h2 style="margin: 0.0px 0.0px 14.9px 0.0px; font: 18.0px Times; -webkit-text-stroke: #000000"><span class="s1"><b>0.2</b></span></h2>
<p class="p2"><span class="s1">Logger BLE</span></p>
<h2 style="margin: 0.0px 0.0px 14.9px 0.0px; font: 18.0px Times; -webkit-text-stroke: #000000"><span class="s1"><b>0.3</b></span></h2>
<p class="p2"><span class="s1">Anàlisi de serveis</span></p>
<h2 style="margin: 0.0px 0.0px 14.9px 0.0px; font: 18.0px Times; -webkit-text-stroke: #000000"><span class="s1"><b>0.4</b></span></h2>
<p class="p2"><span class="s1">Model de dades</span></p>
<h2 style="margin: 0.0px 0.0px 14.9px 0.0px; font: 18.0px Times; -webkit-text-stroke: #000000"><span class="s1"><b>0.5</b></span></h2>
<p class="p2"><span class="s1">Primer widget funcional</span></p>
<p class="p3"><span class="s1"></span><br></p>
<h1 style="margin: 0.0px 0.0px 16.1px 0.0px; font: 24.0px Times; -webkit-text-stroke: #000000"><span class="s1"><b>Objectiu final</b></span></h1>
<p class="p2"><span class="s1">Visualitzar de manera fiable les dades de glucosa al Garmin mantenint sempre la bomba MiniMed com a dispositiu mèdic principal.</span></p>
<p class="p2"><span class="s1">El Garmin és una pantalla secundària.</span></p>
<p class="p3"><span class="s1"></span><br></p>
<h1 style="margin: 0.0px 0.0px 16.1px 0.0px; font: 24.0px Times; -webkit-text-stroke: #000000"><span class="s1"><b>Nota</b></span></h1>
<p class="p2"><span class="s1">Aquest projecte és experimental.</span></p>
<p class="p2"><span class="s1">No substitueix cap dispositiu mèdic ni s'ha d'utilitzar com a única font per prendre decisions terapèutiques.</span></p>
</body>
</html>
Ytext/htmlP_file:///index.html    ( F X n � � �/,/6/7                           /L