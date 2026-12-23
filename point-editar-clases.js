/* Edición de una ocurrencia; mantiene IDs, pagos y estados de asistencia. */
(()=>{'use strict';
 const make=(tag,text,parent)=>{const e=document.createElement(tag);if(text!==undefined)e.textContent=text;parent?.append(e);return e;};
 const dialog=make('dialog',undefined,document.body);dialog.id='pointEditClassDialog';dialog.style.cssText='width:min(760px,96vw);max-height:92vh;overflow:auto;border:1px solid #dfe5ec;border-radius:18px;padding:24px;color:#172033';
 const form=make('form',undefined,dialog);make('h2','Editar y reagendar clase',form);
 make('p','Cambiá la fecha, el horario, el profesor o los jugadores de esta clase. Guardás la misma clase con sus datos actualizados.',form);
 const info=make('p','',form);info.className='muted';
 const grid=make('div',undefined,form);grid.className='grid2';
 const field=(title,type)=>{const label=make('label',title,grid),input=make(type==='select'?'select':'input',undefined,label);if(type!=='select')input.type=type;input.required=true;return input;};
 const date=field('Fecha de la clase','date'),time=field('Horario','select'),teacher=field('Profesor','select');
 make('h3','Jugadores de esta clase',form);const roster=make('div',undefined,form);
 const message=make('p','',form);message.setAttribute('role','status');
 const actions=make('div',undefined,form);actions.className='toolbar';const save=make('button','Guardar y reagendar',actions);save.type='submit';save.className='primary';const cancel=make('button','Volver',actions);cancel.type='button';
 make('p','En clases fijas, estos cambios corresponden sólo a esta fecha. Para suspensiones por lluvia o recuperaciones, usá Clases a recuperar.',form).className='muted';
 let original=[],choices=[],busy=false,opening=0,dayRequest=0;
 // Carga también fechas posteriores a las primeras 1.000 filas del historial.
 async function loadDay(){
  const field=document.querySelector('#agendaDate'),selected=field.value,token=++dayRequest;
  try{const result=await db.from('clases').select('*').eq('fecha',selected).order('hora').order('id');if(result.error)throw result.error;
   if(token!==dayRequest||field.value!==selected)return false;
   const fresh=result.data||[],ids=new Set(fresh.map(c=>c.id));classes=classes.filter(c=>c.fecha!==selected&&!ids.has(c.id)).concat(fresh);renderAgenda();return true;
  }catch(e){if(token===dayRequest&&field.value===selected)setStatus('No se pudo actualizar la fecha de la agenda: '+e.message,true);return false;}
 }
 const baseRefresh=window.refreshAll;window.refreshAll=async()=>{await baseRefresh();return loadDay();};
 document.querySelector('#agendaDate').addEventListener('change',loadDay);
 for(const id of ['prevDay','nextDay','todayBtn'])document.querySelector('#'+id).addEventListener('click',loadDay);

 const option=(select,value,text)=>{const o=make('option',text,select);o.value=value;};
 cancel.onclick=()=>{if(!busy){opening++;dialog.close();}};dialog.addEventListener('cancel',e=>{if(busy)e.preventDefault();else opening++;});
 window.pointEditClass=async id=>{
  if(busy)return;const token=++opening;original=[];choices=[];roster.replaceChildren();message.textContent='Cargando clase…';save.disabled=true;info.textContent='';dialog.showModal();
  try{
   const a=await db.from('clases').select('*').eq('id',id).single();if(a.error)throw a.error;if(!a.data)throw Error('La clase ya no está disponible.');const c=a.data;
   const result=c.grupo_id?await db.from('clases').select('*').eq('grupo_id',c.grupo_id).eq('fecha',c.fecha).eq('hora',c.hora).order('id'):{data:[c]};
   if(result.error)throw result.error;if(token!==opening||!dialog.open)return;
   if(!result.data?.some(r=>r.id===id))throw Error('La clase cambió. Volvé a abrirla.');original=result.data;
   date.value=c.fecha;time.replaceChildren();for(const t of [...new Set([...TIMES,c.hora.slice(0,5)])].sort())option(time,t,t);time.value=c.hora.slice(0,5);
   teacher.replaceChildren();for(const t of teachers.filter(t=>t.activo!==false||t.id===c.profesor_id))option(teacher,t.id,t.nombre);teacher.value=c.profesor_id;
   if(!teacher.value)throw Error('Actualizá la agenda para cargar la lista de profesores.');
   info.textContent=(c.clase_fija_id?'Clase de un turno fijo semanal. ':'Clase única. ')+original.length+' jugador'+(original.length===1?'':'es')+' · Se conservan los importes y la asistencia registrados.';
   for(const row of original){const box=make('div',undefined,roster);box.style.cssText='padding:12px 0;border-bottom:1px solid #dfe5ec';const label=make('label','Jugador / alumno',box),select=make('select',undefined,label);select.required=true;
    const eligible=students.filter(s=>s.activo!==false||s.id===row.alumno_id);option(select,'','Seleccionar jugador');for(const s of eligible)option(select,s.id,s.nombre);select.value=row.alumno_id;
    make('p','Asistencia: '+row.estado+' · Importe: '+money(row.importe_esperado),box).className='muted';choices.push({id:row.id,select});}
   message.textContent='Podés cambiar los jugadores desde los desplegables. Si falta alguien, agregalo primero en Alumnos.';save.disabled=false;
  }catch(e){if(token===opening&&dialog.open)message.textContent='No se pudo abrir la clase: '+e.message;}
 };
 form.onsubmit=async e=>{
  e.preventDefault();if(busy||!original.length||save.disabled||!form.reportValidity())return;
  const participants=choices.map(c=>({id:c.id,alumno_id:c.select.value}));if(new Set(participants.map(p=>p.alumno_id)).size!==participants.length){message.textContent='Elegí un jugador diferente para cada lugar.';return;}
  const selectedDate=date.value;busy=true;save.disabled=cancel.disabled=true;message.textContent='Guardando cambios…';
  try{const r=await db.rpc('hub_clase_editar',{p_original:original,p_fecha:selectedDate,p_hora:time.value,p_profesor:teacher.value,p_alumnos:participants});if(r.error)throw r.error;
   dialog.close();document.querySelector('#agendaDate').value=selectedDate;switchView('agenda');const refreshed=await refreshAll();document.querySelector('#agendaDate').dispatchEvent(new Event('change'));if(refreshed!==false)setStatus('Clase actualizada y reagendada para '+selectedDate+'.');
  }catch(err){message.textContent='No se guardó el cambio: '+err.message+' Si hubo un corte de conexión, actualizá la agenda antes de reintentar.';}
  finally{busy=false;save.disabled=cancel.disabled=false;}
 };
})();
