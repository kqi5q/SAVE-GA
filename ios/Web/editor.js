"use strict";
const $=id=>document.getElementById(id);
let py, rows=[], inputs=[];
const kinds={cash:"المحفظة",bank:"الحساب البنكي",savings:"المدخرات"};
const status=text=>{$("status").textContent=text};
async function init(){
  try{
    py=await loadPyodide({indexURL:new URL("pyodide/",location.href).href});
    for(const file of ["engine.zip","bridge.py"]){
      const response=await fetch(file);
      if(!response.ok) throw Error("Missing "+file);
      py.FS.writeFile("/"+file,new Uint8Array(await response.arrayBuffer()));
    }
    py.runPython("import sys, zipfile\nzipfile.ZipFile('/engine.zip').extractall('/sg')\nsys.path.insert(0,'/sg/engine')\nsys.path.insert(0,'/')\nimport bridge");
    $("file").disabled=false;
    status("المحرك جاهز. اختر ملف JSAV مفكوك التشفير.");
  }catch(e){status("تعذر تشغيل المحرك: "+String(e));}
}
$("file").addEventListener("change",async()=>{
  const file=$("file").files[0]; $("panel").hidden=true; $("advanced").hidden=true; rows=[]; inputs=[]; $("items").replaceChildren(); $("log").hidden=true;
  if(!file||!py)return;
  if(file.size>16*1024*1024){status("حجم الملف أكبر من 16 MB");return;}
  $("file").disabled=true;
  try{
    py.FS.writeFile("/input.jsav",new Uint8Array(await file.arrayBuffer()));
    $("advanced").hidden=false; try { rows=JSON.parse(py.runPython("bridge.scan_file()")); } catch (_) { rows=[]; }
    for(const row of rows){
      const wrap=document.createElement("div");wrap.className="item";
      const label=document.createElement("label");label.textContent=(row.inv===0?"Lucia":row.inv===1?"Jason":"#"+row.inv)+" · "+(kinds[row.kind]||row.kind);
      const small=document.createElement("small");small.textContent="الحد "+row.max.toLocaleString();label.append(small);
      const input=document.createElement("input");input.type="number";input.inputMode="numeric";input.min="0";input.max=String(row.max);input.step="1";input.value=String(row.value);input.setAttribute("aria-label",label.textContent);
      wrap.append(label,input);$("items").append(wrap);inputs.push(input);
    }
    status(rows.length?"تم فتح التخزينة محليًا.":"لم يتم العثور على أرصدة مدعومة في الملف.");
    $("panel").hidden=!rows.length;
  }catch(e){status("الملف غير مدعوم أو تالف: "+String(e));}
  finally{$("file").disabled=false;}
});
$("apply").addEventListener("click",()=>{
  if(!py||!rows.length)return;
  $("apply").disabled=true; $("log").hidden=true;
  try{
    const changes=[];
    for(let i=0;i<rows.length;i++){
      const r=rows[i], v=Number(inputs[i].value);
      if(inputs[i].value.trim()===""||!Number.isSafeInteger(v)||v<0||v>r.max)throw Error("قيمة غير صحيحة");
      if(v!==r.value)changes.push({inv:r.inv,idx:r.idx,newValue:v});
    }
    if(!changes.length)throw Error("لم تغير أي قيمة");
    py.globals.set("changes_json",JSON.stringify(changes));
    const log=JSON.parse(py.runPython("bridge.apply_file(changes_json)"));
    const data=py.FS.readFile("/result.jsav");
    if(data.length>16*1024*1024)throw Error("حجم النتيجة أكبر من الحد");
    let chunks=[];
    for(let i=0;i<data.length;i+=32768)chunks.push(String.fromCharCode(...data.subarray(i,i+32768)));
    const payload=btoa(chunks.join(""));
    if(window.webkit?.messageHandlers?.exportSave)window.webkit.messageHandlers.exportSave.postMessage(payload);
    else {const a=document.createElement("a");a.href=URL.createObjectURL(new Blob([data]));a.download="edited-save.jsav";a.click();setTimeout(()=>URL.revokeObjectURL(a.href),1000);}
    $("log").textContent=JSON.stringify(log,null,2);$("log").hidden=false;
    status("تم إنشاء نسخة معدلة. احتفظ بالملف الأصلي.");
  }catch(e){status("لم يتم تعديل الملف الأصلي: "+String(e));}
  finally{$("apply").disabled=false;}
});
$("inspect").addEventListener("click",()=>{
 try { py.globals.set("tool_name",$("tool").value); $("details").textContent=JSON.stringify(JSON.parse(py.runPython("bridge.inspect_tool(tool_name)")),null,2); }
 catch(e){$("details").textContent=String(e);}
});
$("fullapply").addEventListener("click",()=>{
 $("fullapply").disabled=true;
 try {
  const edits=JSON.parse($("editjson").value);
  py.globals.set("full_json",JSON.stringify(edits));
  const log=JSON.parse(py.runPython("bridge.apply_full_file(full_json)"));
  const data=py.FS.readFile("/result.jsav"); if(data.length>16*1024*1024)throw Error("File too large"); let chunks=[];
  for(let i=0;i<data.length;i+=32768)chunks.push(String.fromCharCode(...data.subarray(i,i+32768)));
  if(!window.webkit?.messageHandlers?.exportSave)throw Error("iOS export bridge unavailable");
  window.webkit.messageHandlers.exportSave.postMessage(btoa(chunks.join("")));
  $("fullstatus").textContent=JSON.stringify(log,null,2);
 }catch(e){$("fullstatus").textContent=String(e);}
 finally{$("fullapply").disabled=false;}
});
init();
