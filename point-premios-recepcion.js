/* Consulta de fidelidad para recepción; comparte el cálculo con Administración. */
(()=>{'use strict';
 if(document.getElementById('pointPremiosRecepcion'))return;
 const main=document.querySelector('main'),nav=document.querySelector('header nav')||document.querySelector('nav');
 if(!main||!nav||typeof db==='undefined'||typeof switchView!=='function')return;
 const make=(tag,text,parent)=>{const e=document.createElement(tag);if(text!==undefined)e.textContent=text;parent?.append(e);return e;};
 const today=()=>new Intl.DateTimeFormat('sv-SE',{timeZone:'America/Argentina/Buenos_Aires',year:'numeric',month:'2-digit',day:'2-digit'}).format(new Date());
 const root=make('section',undefined,main);root.id='pointPremiosRecepcion';root.className='view';
 const button=make('button','🎁 Puntos y premios',nav);button.id='pointPremiosButton';button.type='button';button.dataset.view=root.id;
 make('h2','Puntos y premios de jugadores',root);
 make('p','Consultá los puntos de cada cliente. Al llegar a 10 puntos en el mes, tiene un premio pendiente. El contador empieza de nuevo cada mes y conserva el historial.',root);
 const toolbar=make('div',undefined,root);toolbar.className='toolbar';
 const ml=make('label','Mes',toolbar),month=make('input',undefined,ml);month.type='month';month.value=today().slice(0,7);month.max=month.value;
 const sl=make('label','Buscar jugador',toolbar),search=make('input',undefined,sl);search.type='search';search.placeholder='Nombre o teléfono';
 const fl=make('label','Mostrar',toolbar),filter=make('select',undefined,fl);
 for(const [v,t]of [['todos','Todos los jugadores'],['pendientes','Con premio pendiente'],['puntos','Con puntos'],['entregados','Premio entregado']]){const o=make('option',t,filter);o.value=v;}
 const refresh=make('button','Actualizar puntos',toolbar);refresh.type='button';
 const status=make('p','Consultando puntos…',root);status.setAttribute('role','status');
 const alert=make('div',undefined,root);alert.className='status';alert.setAttribute('role','status');
 const totals=make('p','',root),review=make('div',undefined,root),list=make('div',undefined,root);
 const rules=make('details',undefined,root);make('summary','Cómo se suman los puntos',rules);
 make('p','+1 por cada partido o cancha abierta realizada con asistencia registrada. +1 por el abono mensual de clases y +1 por el abono mensual de cancha. El mismo abono cuenta una sola vez en el mes. Las clases de un abono no agregan puntos adicionales.',rules);
 make('p','Los alquileres de Wona todavía requieren registro manual por administración. Si falta un punto, revisá primero la asistencia y avisá a administración. El detalle se actualiza cada minuto. La entrega del premio se registra en Administración.',rules);
 const style=make('style',undefined,document.head);style.textContent='#pointPremiosRecepcion .toolbar label{min-width:180px}#pointPremiosRecepcion .premios-resultados{overflow:auto;border:1px solid #dfe5ec;border-radius:14px;background:#fff}#pointPremiosRecepcion progress{display:block;width:100px;margin-top:6px;accent-color:#0f766e}#pointPremiosButton{background:#e2f6ef;color:#075d50}#pointPremiosButton.primary{background:#0f766e;color:#fff}#pointPremiosRecepcion details{margin:12px 0}#pointPremiosRecepcion summary{cursor:pointer}';
 let data=null,periodLoaded='',busy=false,queued=false;
 const currentMonth=()=>today().slice(0,7);
 function render(){list.replaceChildren();review.replaceChildren();if(!data)return;const q=search.value.trim().toLocaleLowerCase('es'),all=data.jugadores;
 const pending=all.filter(j=>j.puntos>=10&&!j.premio_entregado);
 alert.textContent=pending.length?'🎁 '+pending.length+' '+(pending.length===1?'jugador tiene':'jugadores tienen')+' premio pendiente en '+periodLoaded+': '+pending.map(j=>j.nombre).join(', ')+'.':'No hay premios pendientes en el mes seleccionado.';
 totals.textContent=all.filter(j=>j.puntos>0).length+' jugadores con puntos · '+pending.length+' premios pendientes · '+all.filter(j=>j.premio_entregado).length+' premios entregados';
 const unidentified=Array.isArray(data.sin_identificar)?data.sin_identificar:[],attendance=Array.isArray(data.sin_asistencia)?data.sin_asistencia:[];
 if(unidentified.length||attendance.length){
  const box=make('details',undefined,review);box.open=true;box.className='status';box.style.background='#fff4dd';box.style.color='#713f12';
  make('summary','Revisar para completar los puntos: '+unidentified.length+' sin identificar · '+attendance.length+' sin presente confirmado',box);
  if(unidentified.length){make('h3','Identidad por revisar',box);make('p','Estas participaciones ya tienen asistencia, pero no se puede elegir una ficha única. Revisá el nombre y teléfono de la inscripción y de Jugadores. Se sumarán al actualizar cuando la identidad quede resuelta.',box);
   for(const m of unidentified)make('p',m.fecha+' · '+m.tipo+' · '+m.detalle,box);}
  if(attendance.length){make('h3','Sin presente confirmado',box);make('p','Son actividades pasadas que todavía no suman puntos. Marcá Presente únicamente a quienes efectivamente participaron.',box);
   for(const m of attendance){const line=make('p',m.fecha+' · '+m.actividad+' · '+m.nombre+' ',box),go=make('button','Ver en Agenda',line);go.type='button';go.onclick=()=>{switchView('agenda');const date=document.querySelector('#agendaDate');if(date){date.value=m.fecha;date.dispatchEvent(new Event('change'));}};}}
 }
 const rows=all.filter(j=>(!q||String(j.nombre+' '+(j.telefono||'')).toLocaleLowerCase('es').includes(q))&&(filter.value==='todos'||filter.value==='pendientes'&&j.puntos>=10&&!j.premio_entregado||filter.value==='puntos'&&j.puntos>0||filter.value==='entregados'&&j.premio_entregado));
 if(!rows.length){make('p','No hay jugadores para ese filtro.',list);return;}
 const wrap=make('div',undefined,list);wrap.className='premios-resultados';const table=make('table',undefined,wrap),head=make('tr',undefined,make('thead',undefined,table));
 for(const t of ['Jugador','Puntos del mes','Premio','Actividades'])make('th',t,head);
 const tbody=make('tbody',undefined,table);
 for(const j of rows){const tr=make('tr',undefined,tbody),who=make('td',j.nombre,tr);if(j.telefono)make('div',j.telefono,who).className='muted';
 const pts=make('td',undefined,tr);make('strong',j.puntos+' / 10',pts);const progress=make('progress',undefined,pts);progress.max=10;progress.value=Math.min(j.puntos,10);progress.setAttribute('aria-label',j.nombre+': '+j.puntos+' puntos');
 const reward=make('td',undefined,tr);if(j.premio_entregado){make('strong','✓ Premio entregado',reward);}else if(j.puntos>=10){make('strong','🎁 Premio pendiente',reward).className='badge good';}else reward.textContent='Faltan '+(10-j.puntos)+' puntos';
 const cell=make('td',undefined,tr),details=make('details',undefined,cell);make('summary','Ver '+j.movimientos.length+' movimientos',details);
 if(!j.movimientos.length)make('p','Sin puntos este mes.',details);
 for(const m of j.movimientos)make('p',new Date(m.fecha+'T12:00:00Z').toLocaleDateString('es-AR',{timeZone:'America/Argentina/Buenos_Aires'})+' · '+m.tipo+' · +1',details);
 }
 }
 async function load(){if(busy){queued=true;return;}if(!/^\d{4}-\d{2}$/.test(month.value)){status.textContent='Elegí un mes válido.';return;}busy=true;queued=false;refresh.disabled=true;const selected=month.value,now=currentMonth();month.max=now;
 if(periodLoaded!==selected){data=null;list.replaceChildren();review.replaceChildren();alert.textContent='';totals.textContent='';}status.textContent='Actualizando puntos…';
 try{const periods=selected===now?[selected]:[selected,now],results=await Promise.all(periods.map(m=>db.rpc('hub_premios_recepcion',{p_mes:m+'-01'})));
 for(const r of results){if(r.error)throw r.error;if(!r.data||!Array.isArray(r.data.jugadores))throw Error('No se pudo leer el listado de puntos.');}
 const live=results[results.length-1].data,waiting=live.jugadores.filter(j=>j.puntos>=10&&!j.premio_entregado).length;
 button.textContent='🎁 Puntos y premios'+(waiting?' · '+waiting+' pendientes':'');
 if(selected!==month.value){queued=true;return;}data=results[0].data;periodLoaded=selected;render();status.textContent='Actualizado '+new Date().toLocaleTimeString('es-AR',{hour:'2-digit',minute:'2-digit'})+' · Participaciones y abonos recalculados desde los registros. Revisión automática cada minuto.';
 }catch(e){if(selected===month.value){status.textContent='No se pudieron actualizar los puntos: '+e.message+(data?' · La última lectura puede estar desactualizada.':'');button.textContent='🎁 Puntos y premios · revisar';}}
 finally{busy=false;refresh.disabled=false;if(queued)load();}
 }
 button.onclick=()=>{switchView(root.id);load();};refresh.onclick=load;month.onchange=load;search.oninput=render;filter.onchange=render;
 if(location.hash==='#puntos'){switchView(root.id);}load();
 setInterval(()=>{if(!document.hidden)load();},60000);document.addEventListener('visibilitychange',()=>{if(!document.hidden)load();});
})();
