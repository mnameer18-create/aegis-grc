import { useMemo, useState } from 'react';
import type { DashboardProps, Widget, WidgetSize, ModuleKey, ViewMode, DashboardMetrics, TrendPoint } from './types';

const NAV: {page: ModuleKey; icon: string; title: string; description: string}[] = [
  {page:'regulatory',icon:'▤',title:'Regulatory Library',description:'BNM source, clauses and applicability'},
  {page:'gap',icon:'◇',title:'Gap Assessment',description:'Assess internal evidence against obligations'},
  {page:'remediation',icon:'↗',title:'Remediation',description:'Actions, evidence, extensions and closure'},
  {page:'cet',icon:'◎',title:'Control Testing',description:'Independent test results and effectiveness'},
  {page:'ai',icon:'✦',title:'Noventra Intelligence',description:'Grounded cross-module assistance'},
  {page:'reports',icon:'▥',title:'Management Reporting',description:'Compliance reporting workspace'}
];
const VIEWS: {id:ViewMode; label:string; icon:string}[] = [
  {id:'data',label:'Data View',icon:'▦'},
  {id:'cards',label:'Card View',icon:'▤'},
  {id:'intelligence',label:'Intelligence View',icon:'✧'}
];
const FALLBACK_CATALOG = [
  ['regulatory_requirements','Regulatory requirements','regulatory'],
  ['gap_findings','Gap findings','gap'],
  ['remediation_actions','Remediation actions','remediation'],
  ['cet_effectiveness','CET effectiveness','cet'],
  ['pending_decisions','Pending decisions','gap'],
  ['overdue_actions','Overdue actions','remediation'],
  ['evidence_review','Evidence review','remediation'],
  ['compliance_trend','Compliance trend','gap']
] as const;
const cardMap: Record<string,ModuleKey> = {
 regulatory_requirements:'regulatory',gap_findings:'gap',remediation_actions:'remediation',
 cet_effectiveness:'cet',pending_decisions:'gap',overdue_actions:'remediation',evidence_review:'remediation',compliance_trend:'gap'
};
function number(value: unknown): string {
 return typeof value === 'number' && Number.isFinite(value) ? value.toLocaleString('en-MY') : '—';
}
function metric(value: unknown): number { return typeof value === 'number' && Number.isFinite(value) ? value : 0; }
function metricSubtitle(key:string,m:DashboardMetrics):string {
 switch(key){
  case 'regulatory_requirements':return number(m.regulatory_pending)+' pending classification or review';
  case 'gap_findings':return number(m.gap_compliant)+' compliant · '+number(m.gap_partial)+' partial · '+number(m.gap_non_compliant)+' gaps';
  case 'remediation_actions':return number(m.actions_closed)+' verified closed';
  case 'cet_effectiveness':return number(m.cet_ineffective)+' ineffective · '+number(m.cet_score)+'% score';
  case 'pending_decisions':return 'Human review required';
  case 'overdue_actions':return 'Past effective due date';
  case 'evidence_review':return 'Awaiting evidence validation';
  default:return 'Source-linked live records';
 }
}
function metricValue(key:string,m:DashboardMetrics):string {
 switch(key){
  case 'regulatory_requirements':return number(m.regulatory_total);
  case 'gap_findings':return number(m.gap_total);
  case 'remediation_actions':return number(m.actions_open);
  case 'cet_effectiveness':return number(m.cet_reviewed)+' / '+number(m.cet_total);
  case 'pending_decisions':return number(m.pending_decisions);
  case 'overdue_actions':return number(m.actions_overdue);
  case 'evidence_review':return number(m.evidence_pending);
  default:return '—';
 }
}
function Trend({data}:{data:TrendPoint[]}){
 const max=Math.max(1,...data.map(t=>metric(t.findings)+metric(t.actions)));
 if(!data.length)return <div className="nr-empty">No trend data available for this reporting period.</div>;
 return <div className="nr-trend" role="img" aria-label="Monthly trend of findings and remediation actions">
  <div className="nr-trend-bars">{data.map((p,i)=>{const v=metric(p.findings)+metric(p.actions);return <div key={i} className="nr-trend-cell" title={p.month+': '+v+' records'}>
   <span className="nr-bar" style={{height:Math.max(2,(v/max)*100)+'%'}} /><span className="nr-trend-month">{p.month}</span>
  </div>})}</div><div className="nr-muted">Findings and remediation actions created by month</div></div>;
}
function Stat({label,value,detail,accent,onClick}:{label:string;value:string;detail:string;accent:string;onClick?:()=>void}){
 return <button className="nr-stat" type="button" onClick={onClick} disabled={!onClick}>
   <span className={'nr-stat-icon nr-'+accent}>{accent==='blue'?'▧':accent==='amber'?'◷':accent==='violet'?'◇':'◎'}</span>
   <span className="nr-stat-label">{label}</span><strong className="nr-stat-value">{value}</strong>
   <span className="nr-stat-detail">{detail}</span>
 </button>;
}
function DataView({data,items,onNavigate,can,previewMode}:{data:DashboardProps['data'];items:Widget[];onNavigate:DashboardProps['onNavigate'];can:(page:ModuleKey)=>boolean;previewMode:boolean}){
 const m=data.metrics||{};
 return <div className="nr-data-view">
  <div className="nr-stat-grid">
   <Stat label="Regulatory requirements" value={number(m.regulatory_total)} detail={metricSubtitle('regulatory_requirements',m)} accent="blue" onClick={can('regulatory')?()=>onNavigate('regulatory'):undefined}/>
   <Stat label="Gap findings" value={number(m.gap_total)} detail={metricSubtitle('gap_findings',m)} accent="violet" onClick={can('gap')?()=>onNavigate('gap'):undefined}/>
   <Stat label="Open remediation" value={number(m.actions_open)} detail={metricSubtitle('remediation_actions',m)} accent="amber" onClick={can('remediation')?()=>onNavigate('remediation'):undefined}/>
   <Stat label="CET reviewed" value={number(m.cet_reviewed)+' / '+number(m.cet_total)} detail={metricSubtitle('cet_effectiveness',m)} accent="green" onClick={can('cet')?()=>onNavigate('cet'):undefined}/>
  </div>
  <div className="nr-data-columns">
   <section className="nr-panel nr-trend-panel">
    <div className="nr-panel-head"><div><div className="nr-overline">OVERVIEW</div><h3>Compliance activity</h3><p>Live records over the selected period</p></div><span className="nr-mini-tag">{previewMode?'Illustrative data':'Source-backed'}</span></div>
    <Trend data={data.trend||[]}/>
   </section>
   <section className="nr-panel">
    <div className="nr-panel-head"><div><div className="nr-overline">ACTION CENTRE</div><h3>Needs attention</h3><p>Review and follow up on open work</p></div></div>
    <div className="nr-attention-list">
      {([['Pending decisions','pending_decisions','gap'],['Overdue actions','overdue_actions','remediation'],['Evidence for review','evidence_review','remediation'],['Ineffective controls','cet_ineffective','cet']] as const).map(([title,key,page])=>
       <button key={key} className="nr-attention-row" type="button" disabled={!can(page)} onClick={()=>onNavigate(page)}>
         <span className="nr-attention-dot"/><span>{title}</span><strong>{number(key==='overdue_actions'?m.actions_overdue:key==='evidence_review'?m.evidence_pending:m[key])}</strong><span>↗</span>
       </button>)}
    </div>
   </section>
  </div>
  <section className="nr-panel"><div className="nr-panel-head"><div><div className="nr-overline">PERSONAL WORKSPACE</div><h3>Selected dashboard widgets</h3><p>Uses your existing saved dashboard layout</p></div></div>
   <div className="nr-widget-grid">{items.filter(w=>w.widget_key!=='compliance_trend').map(w=>{
    const k=w.widget_key, page=cardMap[k],catalog=data.catalog?.find(c=>c.widget_key===k);
    return <button className="nr-mini-widget" type="button" key={k} disabled={!page||!can(page)} onClick={()=>page&&onNavigate(page)}>
      <span>{catalog?.name||FALLBACK_CATALOG.find(c=>c[0]===k)?.[1]||k}</span><strong>{metricValue(k,m)}</strong><small>{metricSubtitle(k,m)}</small>
    </button>
   })}</div>
  </section>
 </div>;
}
function CardView({data,onNavigate,can}:{data:DashboardProps['data'];onNavigate:DashboardProps['onNavigate'];can:(p:ModuleKey)=>boolean}){
 const m=data.metrics||{};
 const entries=[
  {page:'regulatory' as ModuleKey,count:number(m.regulatory_total),secondary:'Regulatory requirements',detail:number(m.regulatory_pending)+' pending review',tone:'blue'},
  {page:'gap' as ModuleKey,count:number(m.gap_total),secondary:'Gap findings',detail:number(m.gap_non_compliant)+' non-compliant',tone:'violet'},
  {page:'remediation' as ModuleKey,count:number(m.actions_open),secondary:'Open actions',detail:number(m.actions_overdue)+' overdue',tone:'amber'},
  {page:'cet' as ModuleKey,count:number(m.cet_reviewed),secondary:'CET items reviewed',detail:number(m.cet_ineffective)+' ineffective',tone:'green'},
  {page:'ai' as ModuleKey,count:'✦',secondary:'Grounded intelligence',detail:'Citations and human decisions',tone:'violet'},
  {page:'reports' as ModuleKey,count:'▥',secondary:'Management oversight',detail:'Reporting workspace',tone:'blue'},
 ];
 return <div className="nr-card-grid">{entries.filter(e=>can(e.page)).map(e=>{
  const nav=NAV.find(n=>n.page===e.page)!;
  return <button className="nr-module-card" type="button" key={e.page} onClick={()=>onNavigate(e.page)}>
   <div className="nr-module-top"><span className={'nr-module-icon nr-'+e.tone}>{nav.icon}</span><span className="nr-module-link">↗</span></div>
   <span className="nr-module-name">{nav.title}</span><strong className="nr-module-value">{e.count}</strong><span className="nr-module-secondary">{e.secondary}</span>
   <div className="nr-module-bottom">{e.detail}</div>
  </button>
 })}</div>;
}
function IntelligenceView({relationships,onNavigate,can}:{relationships:DashboardProps['relationships'];onNavigate:DashboardProps['onNavigate'];can:(p:ModuleKey)=>boolean}){
 if(!can('regulatory')||!can('gap'))return <section className="nr-panel nr-empty">Your assigned role does not permit cross-module source relationships.</section>;
 return <section className="nr-panel nr-intel-panel">
  <div className="nr-panel-head"><div><div className="nr-overline">NOVENTRA INTELLIGENCE</div><h3>Connected compliance relationships</h3><p>Real clause-to-finding references; no AI-generated links</p></div><span className="nr-mini-tag">{relationships.length} verified database links</span></div>
  {!relationships.length?<div className="nr-empty">No matching linked regulatory findings are available in the currently loaded records. An empty graph is more accurate than invented relationships.</div>:
  <div className="nr-relationships">{relationships.slice(0,12).map((r,i)=><div className="nr-relationship" key={(r.finding.id||'finding')+i}>
    <button type="button" className="nr-node nr-node-reg" onClick={()=>onNavigate('regulatory')}><span>REGULATORY REQUIREMENT</span><strong>{r.clause.document_title||'Policy Document'}</strong><small>Clause {r.clause.clause_number||'—'} · {r.clause.classification||'S/G unverified'}</small></button>
    <span className="nr-connector" aria-hidden="true">⟶</span>
    <button type="button" className="nr-node nr-node-gap" onClick={()=>onNavigate('gap')}><span>ASSESSMENT FINDING</span><strong>{r.finding.finding_summary||'Linked finding'}</strong><small>{r.finding.status||'Pending review'} · {r.finding.outcome||'No verdict'}</small></button>
   </div>)}</div>}
   <p className="nr-muted nr-intel-note">Full interactive graph expansion, control mapping and pan/zoom are later milestones. Existing clause text must still be verified against the regulator's source PDFs.</p>
 </section>;
}
export default function Dashboard({data,relationships,permissions,roleLabel,onNavigate,onRefresh,onSave,onChangeLayout,onApplyFilters,initialView='data',previewMode=false}:DashboardProps){
 const [view,setView]=useState<ViewMode>(initialView);
 const [editing,setEditing]=useState(false);
 const [busy,setBusy]=useState(false);
 const [error,setError]=useState('');
 const [items,setItems]=useState<Widget[]>(data.items?.length?data.items:[]);
 const [filters,setFilters]=useState(data.filters||{period_days:365,business_unit:''});
 const [name,setName]=useState(data.active_layout?.name||'My dashboard');
 const can=(page:ModuleKey)=>permissions.includes('page:'+page);
 const allowedItems=useMemo(()=>items.filter(x=>!cardMap[x.widget_key]||can(cardMap[x.widget_key])),[items,permissions]);
 const attention=metric(data.metrics?.pending_decisions)+metric(data.metrics?.actions_overdue)+metric(data.metrics?.cet_ineffective);
 const hasData=!data.loadError&&Boolean(data.metrics);
 const handleRefresh=async()=>{setBusy(true);setError('');try{await onRefresh()}catch(e){setError(e instanceof Error?e.message:'Refresh failed')}finally{setBusy(false)}};
 const handleFilter=async()=>{setBusy(true);setError('');try{await onApplyFilters(filters)}catch(e){setError(e instanceof Error?e.message:'Filter failed')}finally{setBusy(false)}};
 const handleSave=async()=>{setBusy(true);setError('');try{await onSave({name:name.trim()||'My dashboard',is_default:Boolean(data.active_layout?.is_default),items:items.filter(w=>(data.catalog||[]).some(c=>c.widget_key===w.widget_key)),filters});setEditing(false)}catch(e){setError(e instanceof Error?e.message:'Save failed')}finally{setBusy(false)}};
 const changeItem=(key:string,action:'toggle'|'up'|'down'|'size')=>{
  setItems(current=>{
   const arr=current.map(i=>({...i})),idx=arr.findIndex(i=>i.widget_key===key);
   if(action==='toggle')return idx<0?[...arr,{widget_key:key,size:'compact'}]:arr.filter(i=>i.widget_key!==key);
   if(idx<0)return arr;
   if(action==='size'){const sizes:WidgetSize[]=['compact','wide','full'];arr[idx].size=sizes[(sizes.indexOf(arr[idx].size)+1)%sizes.length];return arr;}
   const to=idx+(action==='up'?-1:1);if(to<0||to>=arr.length)return arr;
   [arr[idx],arr[to]]=[arr[to],arr[idx]];return arr;
  });
 };
 return <div className="nr-dashboard">
  <div className="nr-topline"><span className="nr-pill"><i/>NOVENTRA COMPLIANCE</span><span className="nr-role">{roleLabel||'Authorised workspace'} · Malaysia</span></div>
  <header className="nr-heading"><div><div className="nr-overline">YOUR COMPLIANCE COMMAND CENTRE</div><h1>Control the complexity.<br/><em>See the whole picture.</em></h1><p>One connected view of regulatory obligations, assessments, remediation and control effectiveness.</p></div><button className="nr-refresh" type="button" disabled={busy} onClick={handleRefresh}>⟳ <span>{busy?'Refreshing':previewMode?'Refresh preview':'Refresh live data'}</span></button></header>
  <div className="nr-hero"><div><div className="nr-overline">NOVENTRA INTELLIGENCE BRIEF</div><h2>{hasData?attention+' items need your attention':'Live compliance data unavailable'}</h2><p>{hasData?<>{number(data.metrics?.pending_decisions)} pending decisions, {number(data.metrics?.actions_overdue)} overdue actions and {number(data.metrics?.cet_ineffective)} ineffective controls.</>:'No demonstration figures are substituted for unavailable live data.'}</p></div><div className="nr-orbit" aria-hidden="true"><div className="nr-orbit-inner">N</div></div></div>
  <div className="nr-toolbar"><div className="nr-segments" role="group" aria-label="Dashboard view">{VIEWS.map(v=><button key={v.id} aria-pressed={view===v.id} className={view===v.id?'active':''} type="button" onClick={()=>setView(v.id)}><span>{v.icon}</span>{v.label}</button>)}</div><div className="nr-toolbar-actions"><span className="nr-live-label"><i/>{previewMode?'Synthetic preview data':hasData?'Connected to live records':'Connection requires attention'}</span><button type="button" onClick={()=>setEditing(!editing)} className={editing?'nr-outline active':'nr-outline'}>⚙ Customize</button></div></div>
  {(error||data.loadError)&&<div className="nr-alert" role="alert">{error||'Dashboard API unavailable. Existing records are not displayed as synthetic figures.'}<button type="button" onClick={handleRefresh}>Retry</button></div>}
  {editing&&<section className="nr-panel nr-customize"><div className="nr-panel-head"><div><div className="nr-overline">PERSONALISATION</div><h3>Configure your dashboard</h3></div></div><div className="nr-config-grid"><label>Layout name<input value={name} onChange={e=>setName(e.target.value)}/></label><label>Reporting period<select value={filters.period_days||365} onChange={e=>setFilters({...filters,period_days:Number(e.target.value)})}>{[30,90,365,3650].map(v=><option value={v} key={v}>{v===3650?'All available':v+' days'}</option>)}</select></label><label>Business unit filter<input value={filters.business_unit||''} onChange={e=>setFilters({...filters,business_unit:e.target.value})} placeholder="All business units"/></label></div><div className="nr-widget-options">{(data.catalog||FALLBACK_CATALOG.map(([key,title])=>({widget_key:key,name:title}))).map(c=><div key={c.widget_key} className="nr-widget-option"><span>{c.name}</span><div><button type="button" onClick={()=>changeItem(c.widget_key,'up')} aria-label={'Move '+c.name+' up'}>↑</button><button type="button" onClick={()=>changeItem(c.widget_key,'down')} aria-label={'Move '+c.name+' down'}>↓</button><button type="button" onClick={()=>changeItem(c.widget_key,'size')}>Size</button><button type="button" onClick={()=>changeItem(c.widget_key,'toggle')}>{items.some(i=>i.widget_key===c.widget_key)?'Remove':'Add'}</button></div></div>)}</div><div className="nr-config-footer"><button className="nr-outline" type="button" onClick={handleFilter} disabled={busy}>Apply filters</button><button className="nr-primary" type="button" onClick={handleSave} disabled={busy}>Save layout</button></div></section>}
  <div className="nr-body">{!hasData?<section className="nr-panel nr-empty">Sign in with an authorised Noventra role and refresh to load the current dashboard. No sample KPIs are presented as real.</section>:view==='data'?<DataView data={data} items={allowedItems} onNavigate={onNavigate} can={can} previewMode={previewMode}/>:view==='cards'?<CardView data={data} onNavigate={onNavigate} can={can}/>:<IntelligenceView relationships={relationships} onNavigate={onNavigate} can={can}/>}</div>
  <div className="nr-footer"><span>Noventra · Powered by AI</span><span>Controlled decisions remain with authorised people.</span></div>
  {(data.layouts?.length||0)>0&&<div className="nr-layout-switch"><label>Saved layout <select value={data.active_layout?.id||''} onChange={e=>onChangeLayout(e.target.value||null)}><option value="">Default</option>{data.layouts?.map(l=><option key={l.id} value={l.id}>{l.name}</option>)}</select></label></div>}
 </div>;
}
