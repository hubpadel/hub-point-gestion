/* Acceso independiente: nunca reutiliza la sesión compartida de recepción. */
(()=>{'use strict';
 const $=s=>document.querySelector(s),make=(tag,text,parent)=>{const e=document.createElement(tag);if(text!==undefined)e.textContent=text;parent?.append(e);return e;};
 if(!window.supabase){$('#login').onsubmit=e=>e.preventDefault();$('#authStatus').textContent='No se pudo cargar el acceso seguro. Recargá la página.';$('#signup').disabled=true;return;}
 const db=window.supabase.createClient('https://jpzoaskdtgfvvfpdbqox.supabase.co','sb_publishable_yj3PONOs9YIlwYFiqiuV-A_ogIDN-Pr',{auth:{storageKey:'point-logros-personal',storage:window.sessionStorage,persistSession:true,detectSessionInUrl:true}});
 const icons={Oro:'🥇',Plata:'🥈',Bronce:'🥉'};let authorised=false,busy=false,generation=0,loadedPeriod=null,lastLoaded='',loading=false,queued=false,data={candidatos:[],logros:[]},selected=null,lastActivity=Date.now();
 const month=new Intl.DateTimeFormat('sv-SE',{timeZone:'America/Argentina/Buenos_Aires',year:'numeric',month:'2-digit'}).format(new Date());$('#month').value=month;
 function clear(){if(typeof matchPanel!=='undefined')matchPanel.replaceChildren();loadedPeriod=null;lastLoaded='';queued=false;window.PointFinanzas?.clear();window.PointPremios?.clear();generation++;authorised=false;data={candidatos:[],logros:[]};$('#panel').hidden=true;$('#acceso').hidden=false;for(const s of ['#summary','#candidates','#awards','#inactive','#evidence'])$(s).replaceChildren();$('#password').value='';$('#reviewTitle').textContent='';$('#note').value='';$('#status').textContent='';$('#reviewStatus').textContent='';$('#review').close();selected=null;}
 async function lock(){clear();await db.auth.signOut({scope:'local'});$('#authStatus').textContent='Sesión privada cerrada. Volvé a ingresar para ver el análisis.';}
 async function access(){const token=++generation;const {data:session}=await db.auth.getSession();if(token!==generation)return;if(!session.session){clear();return;}const result=await db.rpc('hub_logros_es_admin');if(token!==generation)return;if(result.error||!result.data){await lock();$('#authStatus').textContent='Esta cuenta no tiene acceso al panel privado de administración.';return;}authorised=true;window.PointFinanzas?.authorize(db);window.PointPremios?.authorize(db);lastActivity=Date.now();$('#acceso').hidden=true;$('#panel').hidden=false;$('#authStatus').textContent='';await load();}
 async function login(create){if(busy||!$('#login').reportValidity())return;if(create&&$('#password').value.length<12){$('#authStatus').textContent='Para crear tu acceso, elegí una contraseña de al menos 12 caracteres.';return;}busy=true;$('#authStatus').textContent='Verificando acceso…';try{const email=$('#email').value.trim(),password=$('#password').value;const result=create?await db.auth.signUp({email,password,options:{emailRedirectTo:new URL('administracion.html',location.href).href}}):await db.auth.signInWithPassword({email,password});if(result.error)throw result.error;$('#password').value='';if(create&&!result.data.session){$('#authStatus').textContent='Revisá tu correo y confirmá tu cuenta. Luego volvé a esta pantalla e ingresá. Crear una cuenta no concede acceso de administración a otros correos.';return;}await access();}catch(e){$('#authStatus').textContent='No se pudo ingresar: '+e.message;}finally{busy=false;if(authorised)load();}}
 $('#login').onsubmit=e=>{e.preventDefault();login(false);};$('#signup').onclick=()=>login(true);$('#logout').onclick=lock;
 function period(){const value=$('#month').value;if(!/^\d{4}-\d{2}$/.test(value))throw Error('Elegí un mes');const [y,m]=value.split('-').map(Number);return{p_desde:value+'-01',p_hasta:new Date(Date.UTC(y,m,0)).toISOString().slice(0,10)};}
 async function load(){
  if(!authorised||busy||$('#review').open)return;
  if(loading){queued=true;return;}
  const requestedMonth=$('#month').value,token=++generation;
  loading=true;queued=false;
  if(loadedPeriod!==requestedMonth){matchPanel.replaceChildren();for(const id of ['#summary','#candidates','#awards','#inactive'])$(id).replaceChildren();make('p','Cargando logros…',$('#summary'));}
  $('#status').textContent='Analizando gestiones e inscripciones…';
  try{
   const [result,matchResult]=await Promise.all([
    db.rpc('hub_logros_panel',period()),
    db.rpc('hub_logros_partidos_mensuales',period())
   ]);
   if(token!==generation||!authorised)return;
   if(requestedMonth!==$('#month').value){queued=true;return;}
   if(result.error)throw result.error;
   if(!result.data||!Array.isArray(result.data.candidatos)||!Array.isArray(result.data.logros))throw Error('El servidor no devolvió un análisis válido.');
   monthlyMatches=Array.isArray(matchResult.data)?matchResult.data:[];
   matchesError=matchResult.error?.message||(!Array.isArray(matchResult.data)?'Respuesta inválida.':'');
   data=result.data;loadedPeriod=requestedMonth;lastLoaded=new Date().toLocaleTimeString('es-AR',{hour:'2-digit',minute:'2-digit'});render();
   $('#status').textContent='Actualizado '+lastLoaded+' · Medallas validadas por administración. Revisión automática cada minuto.';
  }catch(e){
   if(token!==generation||!authorised)return;
   const reason=/timeout/i.test(e.message||'')?'La consulta superó el tiempo de espera.':e.message;
   if(loadedPeriod===requestedMonth){$('#status').textContent='No se pudo actualizar: '+reason+' Se conserva el último análisis cargado a las '+lastLoaded+'. Tocá Actualizar análisis para reintentar.';}
   else{for(const id of ['#summary','#candidates','#awards','#inactive'])$(id).replaceChildren();make('p','Resumen no disponible. No se pudieron consultar los logros.',$('#summary'));$('#status').textContent='No se pudo cargar el análisis: '+reason+' Tocá Actualizar análisis para reintentar.';}
  }finally{loading=false;if(queued&&authorised){queued=false;load();}}
 }


 const team = 'Clari y Tamy';
 let monthlyMatches=[],matchesError='';
 const matchPanel=make('section',undefined,$('#summary').parentElement);
 $('#summary').after(matchPanel);
 function renderMonthlyMatches(){
  matchPanel.replaceChildren();
  if(!authorised||loadedPeriod!==$('#month').value)return;
  make('h2','Partidos del mes · '+$('#month').value,matchPanel);
  if(matchesError){make('p','No se pudo consultar el total de partidos. '+matchesError,matchPanel);return;}
  const owner=row=>/^(clari|clara)$/i.test(row.responsable)?'Clari':/^tamy$/i.test(row.responsable)?'Tamy':/clari.*tamy|tamy.*clari/i.test(row.responsable)?team:'Sin asignar';
  const complete=row=>!row.archivado&&Number(row.parejas)===2;
  const teamRows=monthlyMatches.filter(row=>['Clari','Tamy',team].includes(owner(row)));
  const total=teamRows.filter(complete).length;
  make('h3',total+' partidos armados · Clari y Tamy',matchPanel);
  make('p','Se cuentan una vez los partidos con dos parejas inscritas, incluidos los finalizados, por fecha de juego.',matchPanel);
  for(const name of ['Clari','Tamy',team,'Sin asignar']){
   const rows=monthlyMatches.filter(row=>owner(row)===name);
   if(name===team&&!rows.length)continue;
   make('p',name+' · '+rows.filter(complete).length+' completos · '+rows.filter(row=>!row.archivado&&Number(row.parejas)!==2).length+' incompletos · '+rows.filter(row=>row.archivado).length+' archivados',matchPanel);
  }
  const details=make('details',undefined,matchPanel);
  make('summary','Ver los '+monthlyMatches.length+' partidos registrados del mes',details);
  for(const row of monthlyMatches){
   const state=row.archivado?'Archivado':complete(row)?(row.finalizado?'Finalizado':'Completo'):'Incompleto';
   make('p',row.fecha+' · '+String(row.hora).slice(0,5)+' · '+row.titulo+' · '+owner(row)+' · '+row.parejas+' parejas · '+state,details);
  }
 }

 function details(t,parent){const e=make('p',undefined,parent);e.className='evidence';e.textContent='Cliente: '+t.cliente+'\nActividad: '+t.actividad+'\nPrograma: '+t.programa+'\nFecha: '+t.fecha+'\nRespaldo: '+t.respaldo+'\nReferencia: '+t.fuente+' · '+t.fuente_id+'\nInició la gestión (según registro): '+t.inicio_gestion+'\nResponsable propuesto para el cierre: '+(t.empleada||'A verificar')+'\nResultado de la tarea: '+t.estado_tarea+'\nNotas de recepción: '+(t.notas||'Sin notas')+(t.identidad_por_nombre?'\nAtención: coincidencia por nombre; verificá la identidad.':'');}
 function review(t,annul=false){selected={...t,annul};$('#reviewTitle').textContent=annul?'Anular medalla · '+t.detalle.cliente:'Verificar logro · '+t.cliente;$('#evidence').replaceChildren();details(annul?t.detalle:t,$('#evidence'));$('#creditWrap').hidden=annul;$('#note').value='';$('#note').required=annul||!!t.tipo_extra&&!t.empleada;$('#approve').textContent=annul?'Confirmar anulación':'Validar y otorgar '+icons[t.medalla]+' '+t.medalla;$('#discard').hidden=annul;$('#reviewStatus').textContent='';$('#review').showModal();}
 function render(){if(loadedPeriod!==$('#month').value)return;renderMonthlyMatches();for(const id of ['#summary','#candidates','#awards','#inactive'])$(id).replaceChildren();const approved=data.logros.filter(t=>t.estado==='Aprobado'&&t.vigente);
  const card = make('section', undefined, $('#summary'));
  card.className = 'person';
  card.style.gridColumn = '1 / -1';
  const head = make('div', undefined, card);
  head.className = 'person-head';
  make('h3', 'Equipo · ' + team, head);
  make('span', approved.length + (approved.length === 1 ? ' logro' : ' logros'), head).className = 'total';
  const medals = make('div', undefined, card);
  medals.className = 'medals';
  for (const medal of ['Oro', 'Plata', 'Bronce']) {
    const part = make('div', undefined, medals);
    make('b', icons[medal] + ' ' + approved.filter(t => t.medalla === medal).length, part);
    make('small', medal, part);
  }
  const clients = new Set(approved.filter(t => !t.detalle?.es_partido_armado).map(t => t.cliente_clave));
  const matches = approved.filter(t => t.detalle?.es_partido_armado).length;
  make('p', clients.size + ' clientes incorporados · ' + matches + ' partidos armados validados', card);
  const candidates=data.candidatos;if(!candidates.length)make('p','No hay nuevos logros para verificar en este filtro. Las consultas de interés y los datos sin vínculo suficiente no generan medallas.', $('#candidates'));
  for(const c of candidates){const card=make('article',undefined,$('#candidates'));card.className='record';make('h3',c.programa+' · '+c.cliente,card);make('p',icons[c.medalla]+' '+c.tipo_logro+' · '+c.fecha,card);make('p',c.actividad+' · '+c.respaldo,card);if(c.identidad_por_nombre)make('p','Revisar identidad: coincidencia por nombre',card).className='warning';const b=make('button','Ver respaldo y validar logro',card);b.type='button';b.onclick=()=>review(c);}
  const rows=approved;if(!rows.length)make('p','Todavía no hay medallas aprobadas en este mes y filtro.',$('#awards'));
  for(const a of rows){const card=make('article',undefined,$('#awards'));card.className='record';make('h3',icons[a.medalla]+' '+a.medalla+' · '+team,card);make('p',a.detalle.cliente+' · '+a.detalle.actividad+' · '+a.detalle.fecha,card);make('p',a.detalle.tipo_logro,card);if(a.observacion)make('p','Administración: '+a.observacion,card);const d=make('details',undefined,card);make('summary','Ver detalle del logro',d);details(a.detalle,d);const b=make('button','Anular logro',d);b.type='button';b.onclick=()=>review(a,true);}
  const inactive=data.logros.filter(t=>t.estado!=='Aprobado'||!t.vigente);if(!inactive.length)make('p','Sin registros para este filtro.',$('#inactive'));for(const t of inactive)make('p',(t.estado==='Aprobado'?'No suma: inscripción cancelada o sin respaldo vigente':t.estado)+' · '+t.detalle.cliente+' · '+t.programa+' · '+team+': '+t.observacion,$('#inactive'));
 }
 $('#reviewForm').onsubmit=async e=>{e.preventDefault();if(busy||!authorised||!selected)return;const current=selected,discard=e.submitter===$('#discard');if((discard||current.annul)&&!$('#note').value.trim()){$('#reviewStatus').textContent='Indicá el motivo para conservar la revisión.';return;}busy=true;for(const b of $('#reviewForm').querySelectorAll('button'))b.disabled=true;try{const result=current.tipo_extra&&!current.annul?await db.rpc('hub_logros_resolver_resultado',{p_fuente:current.fuente,p_fuente_id:current.fuente_id,p_empleada:team,p_aprobar:!discard,p_observacion:$('#note').value.trim()}):current.annul?await db.rpc('hub_logros_anular',{p_id:current.id,p_motivo:$('#note').value.trim()}):await db.rpc('hub_logros_resolver',{p_fuente:current.fuente,p_fuente_id:current.fuente_id,p_tarea:current.tarea_id,p_empleada:team,p_aprobar:!discard,p_observacion:$('#note').value.trim()});if(result.error)throw result.error;if(!authorised)return;$('#review').close();selected=null;busy=false;await load();}catch(e){$('#reviewStatus').textContent='No se guardó: '+e.message;}finally{busy=false;for(const b of $('#reviewForm').querySelectorAll('button'))b.disabled=false;}};
 $('#cancel').onclick=()=>$('#review').close();$('#refresh').onclick=load;$('#month').onchange=load;
 for(const event of ['pointerdown','keydown'])document.addEventListener(event,()=>lastActivity=Date.now(),{passive:true});
 setInterval(()=>{if(authorised&&Date.now()-lastActivity>15*60*1000){lock();return;}if(authorised&&!document.hidden)load();},60000);
 document.addEventListener('visibilitychange',()=>{if(!document.hidden&&authorised){if(Date.now()-lastActivity>15*60*1000)lock();else load();}});
 db.auth.onAuthStateChange((event)=>{if(event==='SIGNED_OUT')clear();else if(event==='SIGNED_IN'||event==='TOKEN_REFRESHED')setTimeout(access,0);});access();
})();



