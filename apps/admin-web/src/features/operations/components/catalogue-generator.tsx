'use client';
import {useEffect,useState} from 'react';
import {useQuery,useQueryClient} from '@tanstack/react-query';
import {Button} from '@/components/ui/button';
import {operationUrl,operationsRequest} from '@/features/operations/api/service';

const base='/v1/manager/stores/{store_id}';
type Part={sku_code:string;quantity:number;free_quantity:number};
type Source={id:string;name:string;version_id:string};
type Props={store:string;version:string;name:string;kind:string;parts:Part[];refresh:()=>Promise<unknown>};

export function CatalogueGenerator({store,version,name,kind,parts,refresh}:Props){
 const manual=!parts.length;
 const [search,setSearch]=useState('');
 const [chosen,choose]=useState('');
 const [count,setCount]=useState(2);
 const [layout,setLayout]=useState(kind==='PREASSEMBLED_COMBO'?'grid':'auto');
 const [rights,setRights]=useState(false);
 const [preview,setPreview]=useState<{url:string;blob:Blob;key:string}|null>(null);
 const [busy,setBusy]=useState(false);
 const [message,setMessage]=useState('');
 const [saved,setSaved]=useState('');
 const [published,setPublished]=useState(false);
 const cache=useQueryClient();
 const sources=useQuery({
  queryKey:['catalogue-sources',store,version,parts,search],
  queryFn:({signal})=>Promise.all((manual?[search]:parts.map(p=>'sku:'+p.sku_code)).map(async q=>{
   const rows=await operationsRequest(operationUrl(base+'/combo-images/sources',store,{q}),{signal}) as Source[];
   return rows.filter(s=>s.version_id!==version);
  })),retry:false,refetchOnWindowFocus:false
 });
 useEffect(()=>()=>{if(preview)URL.revokeObjectURL(preview.url)},[preview]);
 function clear(){setPreview(null);setSaved('');setPublished(false);setMessage('');setRights(false)}
 const groups=sources.data??[];
 const ids=manual?Array<string>(count).fill(chosen):groups.flatMap((rows,i)=>Array<string>(parts[i].quantity).fill(rows[0]?.id??''));
 const missing=parts.filter((_,i)=>!groups[i]?.length);
 async function generate(){
  setBusy(true);setMessage('');setPreview(null);setSaved('');setPublished(false);
  try{
   const res=await fetch(operationUrl(base+'/combo-images/render',store),{method:'POST',headers:{'Content-Type':'application/json','Idempotency-Key':crypto.randomUUID()},body:JSON.stringify({media_ids:ids,layout,version_id:version,composition_rights_confirmed:true})});
   if(!res.ok||!res.headers.get('content-type')?.startsWith('image/webp'))throw new Error('Unable to compose this recipe. Refresh the product and check source approvals.');
   const blob=await res.blob();setPreview({blob,url:URL.createObjectURL(blob),key:crypto.randomUUID()});
  }catch(e){setMessage(e instanceof Error?e.message:'Generation failed.')}finally{setBusy(false)}
 }
 async function save(publish:boolean){
  if(!preview)return;
  setBusy(true);setMessage('');
  let id=saved;
  try{
   if(!id){
    const form=new FormData();form.set('file',preview.blob,'catalogue.webp');form.set('alt_text',name.slice(0,160));form.set('display_order','0');
    const row=await operationsRequest(operationUrl(base+'/products/{version_id}/media',store,{version_id:version}),{method:'POST',headers:{'Idempotency-Key':preview.key},body:form}) as {id:string};
    id=row.id;setSaved(id);
   }
   if(publish){
    await operationsRequest(operationUrl(base+'/media/{media_id}/state',store,{media_id:id}),{method:'POST',headers:{'Content-Type':'application/json','Idempotency-Key':crypto.randomUUID()},body:JSON.stringify({action:'publish'})});
    setPublished(true);
   }
   setMessage(publish?'Published to the customer gallery.':'Saved privately for review.');
  }catch(e){setMessage((id?'Saved privately. Publication failed. ':'Save failed. ')+(e instanceof Error?e.message:''))}
  finally{setBusy(false);if(id){void refresh();void cache.invalidateQueries({queryKey:['marketing-media',store,version]})}}
 }
 return <fieldset disabled={busy} className="grid gap-3 rounded-xl border p-4 text-sm">
 <legend className="px-1 font-semibold">Generate catalogue image</legend>
 {manual&&<div className="grid gap-2">
 <input className="rounded border p-2" aria-label="Find source product" placeholder="Search approved product photos" value={search} onChange={e=>{setSearch(e.target.value);choose('');clear()}}/>
 <select className="rounded border bg-background p-2" aria-label="Source product" value={chosen} onChange={e=>{choose(e.target.value);clear()}}><option value="">Choose a source photo</option>{groups[0]?.map((s,i)=><option key={s.id} value={s.id}>{s.name} ({i+1})</option>)}</select>
 <label>Units per pack <select className="rounded border bg-background p-2" value={count} onChange={e=>{setCount(Number(e.target.value));clear()}}>{[2,3,4,5,6].map(n=><option key={n}>{n}</option>)}</select></label></div>}
 {sources.isLoading?<p>Loading approved photos...</p>:sources.isError?<Button type="button" onClick={()=>void sources.refetch()}>Retry loading photos</Button>:<>
 {missing.length>0&&<p role="alert">Approve a source image for {missing.map(p=>p.sku_code).join(', ')} first.</p>}
 {ids.length>6?<p>This layout supports up to six units. Upload a full pack photo instead.</p>:<div className="flex flex-wrap gap-3">{groups.map((rows,i)=>{
 const item=manual?rows.find(s=>s.id===chosen):rows[0];
 return item&&<div className="flex items-center gap-2 rounded-lg border px-2" key={item.id}>
 {/* eslint-disable-next-line @next/next/no-img-element */}
 <img className="size-14 object-contain" alt={item.name} src={operationUrl(base+'/media/{media_id}/preview',store,{media_id:item.id})}/>
 <span>{manual?count:parts[i].quantity} x {item.name}</span></div>
 })}</div>}
 </>}
 <label>Layout <select className="rounded border bg-background p-2" value={layout} onChange={e=>{setLayout(e.target.value);clear()}}><option value="auto">Automatic</option><option value="row">Single row</option><option value="grid">Grid</option></select></label>
 <label className="flex items-start gap-2"><input type="checkbox" checked={rights} onChange={e=>{clear();setRights(e.target.checked)}}/>I have permission to combine these photos and the quantities match the pack.</label>
 <Button type="button" variant="outline" disabled={busy||!rights||sources.isFetching||sources.isError||ids.length<2||ids.length>6||ids.some(id=>!id)} onClick={generate}>{busy?'Working...':preview?'Regenerate':'Generate catalogue image'}</Button>
 {preview&&<>
 {/* eslint-disable-next-line @next/next/no-img-element */}
 <img src={preview.url} alt={name+' preview'} className="mx-auto max-h-72 rounded-xl border object-contain"/>
 <div className="flex flex-wrap justify-center gap-2">
 <Button type="button" variant="outline" disabled={busy||!!saved} onClick={()=>save(false)}>Save privately</Button>
 <Button type="button" disabled={busy||published} onClick={()=>save(true)}>{saved?'Publish':'Save and publish'}</Button>
 </div></>}
 {message&&<p role="status">{message}</p>}
 </fieldset>
}
