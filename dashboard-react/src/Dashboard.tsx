import { useEffect, useMemo, useState } from 'react';
import type {
  DashboardProps, DashboardFilters, DashboardMetrics, ModuleKey, RegulatoryDocumentSummary,
  RemediationSummary, TrendPoint, ViewMode, Widget, WidgetSize
} from './types';

const PAGE_ITEMS: Array<{page:ModuleKey;label:string;symbol:string;description:string}> = [
 {page:'regulatory',label:'Regulatory Library',symbol:'▤',description:'Policy documents and clauses'},
 {page:'gap',label:'Gap Assessment',symbol:'◎',description:'Assessment and evidence'},
 {page:'remediation',label:'Findings & Remediation',symbol:'▣',description:'Corrective actions'},
 {page:'cet',label:'Control Effectiveness',symbol:'◇',description:'Testing and assurance'},
 {page:'ai',label:'Noventra Intelligence',symbol:'✦',description:'AI-assisted analysis'},
 {page:'reports',label:'Reporting & Insights',symbol:'▥',description:'Management reporting'}
];
const WIDGET_NAMES:Record<string,string>={
 regulatory_requirements:'Regulatory requirements',gap_findings:'Gap findings',
 remediation_actions:'Remediation actions',cet_effectiveness:'CET effectiveness',
 pending_decisions:'Pending decisions',overdue_actions:'Overdue actions',
 evidence_review:'Evidence review',compliance_trend:'Compliance trend'
};
const numeric=(x:unknown):number|undefined=>typeof x==='number'&&Number.isFinite(x)?x:undefined;
const pretty=(x:unknown):string=>numeric(x)===undefined?'—':Number(x).toLocaleString('en-MY');
const clamp=(x:number):number=>Math.min(100,Math.max(0,x));
const canUse=(permissions:string[],page:ModuleKey):boolean=>permissions.includes('page:'+page);
function targetForWidget(key:string):ModuleKey{
 return key==='regulatory_requirements'?'regulatory':
        key==='cet_effectiveness'?'cet':
        key==='remediation_actions'||key==='overdue_actions'||key==='evidence_review'?'remediation':'gap';
}
function pct(n:number|undefined,d:number|undefined):number|undefined{
 return n!==undefined&&d!==undefined&&d>0?clamp(n/d*100):undefined;
}
function shortDate(raw?:string):string{
 if(!raw)return 'Date not set';
 const d=new Date(raw+'T12:00:00');
 return Number.isNaN(d.getTime())?raw:d.toLocaleDateString('en-MY',{day:'2-digit',month:'short',year:'numeric'});
}
function TrendChart({trend}:{trend:TrendPoint[]}){
 const values=trend.map(x=>(numeric(x.findings)||0)+(numeric(x.actions)||0));
 if(!trend.length)return <div className="ne-empty">No compliance activity recorded for this period.</div>;
 const width=720,height=175,pad=18,max=Math.max(1,...values);
 const points=values.map((v,i)=>{
   const x=pad+(i*(width-2*pad)/Math.max(1,values.length-1));
   return [x,height-pad-v/max*(height-45)] as const;
 });
 const path=points.map(([x,y])=>x+','+y).join(' ');
 const area=pad+','+(height-pad)+' '+path+' '+(width-pad)+','+(height-pad);
 return <div className="ne-chart" role="img" aria-label="Monthly findings and actions created, by month">
  <svg viewBox={`0 0 ${width} ${height}`} preserveAspectRatio="none" aria-hidden="true">
   <defs><linearGradient id="neTrendFill" x1="0" x2="0" y1="0" y2="1"><stop offset="0%" stopColor="#71bda3" stopOpacity=".27"/><stop offset="100%" stopColor="#71bda3" stopOpacity=".01"/></linearGradient></defs>
   {[0.25,0.5,0.75,1].map(f=><line key={f} x1={pad} x2={width-pad} y1={(height-pad)-(height-45)*f} y2={(height-pad)-(height-45)*f} stroke="#e2eae6" strokeDasharray="4 5"/>)}
   <polygon points={area} fill="url(#neTrendFill)"/>
   <polyline points={path} fill="none" stroke="#128c65" strokeWidth="3" strokeLinecap="round" strokeLinejoin="round" vectorEffect="non-scaling-stroke"/>
   {points.map(([x,y],i)=><circle key={i} cx={x} cy={y} r="4" fill="#fff" stroke="#128c65" strokeWidth="2.5" vectorEffect="non-scaling-stroke"/>)}
  </svg>
  <div className="ne-chart-axis">{trend.map((t,i)=><span key={i}>{t.month}</span>)}</div>
 </div>;
}
function Gauge({score,label}:{score:number|undefined;label:string}){
 const shown=score===undefined?'—':score.toFixed(1)+'%';
 return <div className="ne-health-gauge" style={{'--ne-score':(score===undefined?0:clamp(score))+'%'} as React.CSSProperties}>
  <div className="ne-gauge-center"><strong>{shown}</strong><span>{label}</span></div>
 </div>;
}
function Sidebar({permissions,onNavigate,onSignOut}:{permissions:string[];onNavigate:(p:ModuleKey)=>void;onSignOut?:()=>void}){
 return <aside className="ne-sidebar" aria-label="Noventra dashboard navigation">
  <div className="ne-logo"><div className="ne-logo-mark">N</div><div><strong>Noventra</strong><small>AI-Powered GRC</small></div></div>
  <div className="ne-nav-caption">WORKSPACE</div>
  <button type="button" className="ne-nav-entry active" aria-current="page"><span>⌂</span> Command Centre</button>
  {PAGE_ITEMS.filter(i=>canUse(permissions,i.page)).map(i=>
   <button type="button" className="ne-nav-entry" key={i.page} onClick={()=>onNavigate(i.page)} title={i.description}><span>{i.symbol}</span>{i.label}</button>
  )}
  <div className="ne-side-spacer"/>
  <div className="ne-side-identity"><span className="ne-id-icon">✓</span><span>Permission-controlled<br/>Compliance workspace</span></div>
  {onSignOut&&<button type="button" className="ne-side-exit" onClick={onSignOut}>↪ Sign out</button>}
  <div className="ne-sidebar-foot">NOVENTRA · GOVERNED INTELLIGENCE</div>
 </aside>;
}
function Kpi({title,value,detail,tone,symbol,onClick}:{title:string;value:string;detail:string;tone:string;symbol:string;onClick?:()=>void}){
 return <button className={'ne-kpi ne-kpi-'+tone} type="button" onClick={onClick} disabled={!onClick}>
  <span className="ne-kpi-symbol">{symbol}</span><span className="ne-kpi-main"><span className="ne-kpi-title">{title}</span><strong>{value}</strong><small>{detail}</small></span><span className="ne-kpi-arrow">↗</span>
 </button>;
}
function Milestones({actions,onNavigate,can}:{actions:RemediationSummary[];onNavigate:(p:ModuleKey)=>void;can:boolean}){
 const list=actions.filter(x=>x.revised_due_date||x.due_date).sort((a,b)=>
  String(a.revised_due_date||a.due_date).localeCompare(String(b.revised_due_date||b.due_date))).slice(0,4);
 return <section className="ne-panel ne-milestones">
  <div className="ne-panel-head"><div><span className="ne-overline">UPCOMING</span><h3>Compliance milestones</h3></div>{can&&<button type="button" className="ne-text-link" onClick={()=>onNavigate('remediation')}>View all →</button>}</div>
  {list.length?<div className="ne-milestone-track">{list.map((x,i)=><button className="ne-milestone" type="button" key={x.id||i} disabled={!can} onClick={()=>onNavigate('remediation')}>
   <span className="ne-milestone-node">{i+1}</span><strong>{x.action_title||'Remediation action'}</strong>
   <span>{shortDate(x.revised_due_date||x.due_date)}</span>
   <small>{x.status||'Status not set'}</small>
  </button>)}</div>:<div className="ne-empty">No dated remediation milestones in your authorised records.</div>}
  <p className="ne-caption">Shows recorded remediation due dates, not inferred BNM regulatory deadlines.</p>
 </section>;
}
function BnmCoverage({documents,onNavigate,can}:{documents:RegulatoryDocumentSummary[];onNavigate:(p:ModuleKey)=>void;can:boolean}){
 const docs=documents.filter(x=>!x.is_test_data).slice(0,5);
 return <section className="ne-panel ne-coverage">
  <div className="ne-panel-head"><div><span className="ne-overline">REGULATORY LIBRARY</span><h3>Document review coverage</h3></div>{can&&<button className="ne-text-link" type="button" onClick={()=>onNavigate('regulatory')}>Library →</button>}</div>
  {docs.length?docs.map((d,i)=>{
   const total=numeric(d.clause_count), pending=numeric(d.pending_review_count);
   const score=total===undefined||pending===undefined?undefined:pct(Math.max(0,total-pending),total);
   return <button type="button" key={d.id||i} className="ne-coverage-line" disabled={!can} onClick={()=>onNavigate('regulatory')}>
    <span className="ne-coverage-label">{d.title||'Untitled Policy Document'}</span>
    <span className="ne-coverage-track"><i style={{width:(score||0)+'%'}}/></span>
    <span className="ne-coverage-percent">{score===undefined?'—':Math.round(score)+'%'}</span>
   </button>;
  }):<div className="ne-empty">No reviewed source records available.</div>}
  <p className="ne-caption">Progress reflects recorded clause review, not regulatory compliance or verified source completeness.</p>
 </section>;
}
function ActionList({actions,metrics,onNavigate,can}:{actions:RemediationSummary[];metrics:DashboardMetrics;onNavigate:(p:ModuleKey)=>void;can:boolean}){
 const top=actions.filter(x=>!['closed','validated','completed'].includes(String(x.status||'').toLowerCase())).slice(0,4);
 return <section className="ne-panel ne-priorities">
  <div className="ne-panel-head"><div><span className="ne-overline">ACTION MANAGEMENT</span><h3>Remediation priorities</h3></div>{can&&<button className="ne-text-link" type="button" onClick={()=>onNavigate('remediation')}>View all →</button>}</div>
  {top.length?<div className="ne-priority-list">{top.map((a,i)=>{
   const severity=String(a.severity||a.priority||'open').toLowerCase();
   const label=severity.includes('high')||severity.includes('critical')?'High':severity.includes('medium')?'Medium':severity.includes('low')?'Low':'Open';
   return <button type="button" key={a.id||i} className="ne-priority-line" disabled={!can} onClick={()=>onNavigate('remediation')}><span className={'ne-severity ne-severity-'+label.toLowerCase()}>{label}</span><span>{a.action_title||'Remediation action'}</span><small>{shortDate(a.revised_due_date||a.due_date)}</small></button>;
  })}</div>:<div className="ne-empty">{pretty(metrics.actions_open)} actions open · individual priority records unavailable in this view.</div>}
 </section>;
}
function DataView({data,documents,actions,onNavigate,can,previewMode}:{data:DashboardProps['data'];documents:RegulatoryDocumentSummary[];actions:RemediationSummary[];onNavigate:(p:ModuleKey)=>void;can:(p:ModuleKey)=>boolean;previewMode:boolean}){
 const m=data.metrics||{};
 const score=numeric(m.cet_score);
 return <div className="ne-data-view">
  <div className="ne-primary-panels">
   <section className="ne-panel ne-score-panel">
    <div className="ne-panel-head"><div><span className="ne-overline">CONTROL ASSURANCE</span><h3>Control effectiveness score</h3></div><span title="From the existing CET score metric, not a universal compliance score" className="ne-info">ⓘ</span></div>
    <div className="ne-score-content"><Gauge score={score} label="CET score"/><div className="ne-score-side"><strong>{pretty(m.cet_reviewed)} / {pretty(m.cet_total)}</strong><span>controls reviewed</span><div className="ne-score-divider"/><strong>{pretty(m.cet_ineffective)}</strong><span>ineffective controls</span></div></div>
    <div className="ne-score-foot">A measurable control-assurance signal, with human review retained.</div>
   </section>
   <section className="ne-panel ne-trend-panel"><div className="ne-panel-head"><div><span className="ne-overline">MOVEMENT</span><h3>Compliance activity trend</h3></div><span className="ne-subtle-chip">{previewMode?'Demo trends':'Recorded activity'}</span></div>
    <TrendChart trend={data.trend||[]}/>
   </section>
  </div>
  <Milestones actions={actions} onNavigate={onNavigate} can={can('remediation')}/>
  <div className="ne-secondary-panels">
   <ActionList actions={actions} metrics={m} onNavigate={onNavigate} can={can('remediation')}/>
   <section className="ne-panel ne-readiness"><div className="ne-panel-head"><div><span className="ne-overline">REVIEW QUEUE</span><h3>Audit readiness signals</h3></div></div>
    <div className="ne-readiness-stat"><div><strong>{pretty(m.pending_decisions)}</strong><span>Pending decisions</span></div><div><strong>{pretty(m.evidence_pending)}</strong><span>Evidence to review</span></div><div><strong>{pretty(m.actions_overdue)}</strong><span>Overdue actions</span></div></div>
    <p className="ne-caption">Operational indicators only; not a certified audit-readiness rating.</p>
   </section>
   <BnmCoverage documents={documents} onNavigate={onNavigate} can={can('regulatory')}/>
  </div>
 </div>;
}
function CardView({data,documents,onNavigate,can}:{data:DashboardProps['data'];documents:RegulatoryDocumentSummary[];onNavigate:(p:ModuleKey)=>void;can:(p:ModuleKey)=>boolean}){
 const m=data.metrics||{};
 const cards=[
  {page:'regulatory' as ModuleKey,icon:'▤',title:'Regulatory Library',value:pretty(m.regulatory_total),note:pretty(documents.length)+' available document records'},
  {page:'gap' as ModuleKey,icon:'◎',title:'Gap Assessment',value:pretty(m.gap_total),note:pretty(m.gap_pending)+' pending review'},
  {page:'remediation' as ModuleKey,icon:'↗',title:'Remediation',value:pretty(m.actions_open),note:pretty(m.actions_overdue)+' overdue actions'},
  {page:'cet' as ModuleKey,icon:'◇',title:'Control Effectiveness',value:pretty(m.cet_reviewed),note:pretty(m.cet_ineffective)+' ineffective tests'},
  {page:'ai' as ModuleKey,icon:'✦',title:'Noventra Intelligence',value:'AI',note:'Source-grounded assistance'},
  {page:'reports' as ModuleKey,icon:'▥',title:'Management Reporting',value:'↗',note:'Open authorised reports'}
 ];
 return <div className="ne-card-view">{cards.filter(c=>can(c.page)).map(c=><button type="button" className="ne-module-card ne-panel" key={c.page} onClick={()=>onNavigate(c.page)}>
  <div className="ne-module-icon">{c.icon}</div><div className="ne-module-name">{c.title}</div><strong>{c.value}</strong><span>{c.note}</span><div className="ne-module-bottom">Open workspace <b>↗</b></div>
 </button>)}</div>;
}
function IntelligenceView({relationships,onNavigate,can}:{relationships:DashboardProps['relationships'];onNavigate:(p:ModuleKey)=>void;can:(p:ModuleKey)=>boolean}){
 return <div className="ne-intelligence-view">
  <section className="ne-panel"><div className="ne-panel-head"><div><span className="ne-overline">SOURCE-LINKED INTELLIGENCE</span><h3>Regulation to finding relationships</h3></div><span className="ne-subtle-chip">{relationships.length} database links</span></div>
  {!can('regulatory')||!can('gap')?<div className="ne-empty">Your assigned role cannot view this cross-module relationship.</div>:!relationships.length?<div className="ne-empty">No source-linked relationships are available in your authorised records.</div>:<div className="ne-link-list">{relationships.slice(0,12).map((r,i)=><div className="ne-linked-row" key={r.finding.id||i}>
   <button type="button" onClick={()=>onNavigate('regulatory')}><small>BNM REGULATORY SOURCE</small><strong>{r.clause.document_title||'Policy Document'}</strong><span>Clause {r.clause.clause_number||'—'} · {r.clause.classification||'Classification pending'}</span></button>
   <span className="ne-link-arrow">⟶</span>
   <button type="button" onClick={()=>onNavigate('gap')}><small>LINKED ASSESSMENT</small><strong>{r.finding.finding_summary||'Gap finding'}</strong><span>{r.finding.status||'Pending review'}</span></button>
  </div>)}</div>}
  <p className="ne-caption">These links come from recorded foreign keys. Regulatory text and source hierarchy still require verification.</p></section>
 </div>;
}
export default function Dashboard({
 data,relationships,permissions,roleLabel,onNavigate,onRefresh,onSave,onChangeLayout,onApplyFilters,
 regulatoryDocuments=[],remediationActions=[],onSignOut,initialView='data',previewMode=false,embedded=false
}:DashboardProps){
 const [view,setView]=useState<ViewMode>(initialView);
 const [editing,setEditing]=useState(false),[busy,setBusy]=useState(false),[error,setError]=useState('');
 const [items,setItems]=useState<Widget[]>(data.items||[]);
 const [filters,setFilters]=useState<DashboardFilters>(data.filters||{period_days:365,business_unit:''});
 const [name,setName]=useState(data.active_layout?.name||'My dashboard');
 useEffect(()=>{setItems(data.items||[])},[data.items]);
 useEffect(()=>{setFilters(data.filters||{period_days:365,business_unit:''})},[data.filters]);
 const can=(page:ModuleKey)=>canUse(permissions,page);
 const hasData=!data.loadError&&!!data.metrics;
 const m=data.metrics||{};
 const grouped=useMemo(()=>[numeric(m.pending_decisions),numeric(m.actions_overdue),numeric(m.cet_ineffective)], [m.pending_decisions,m.actions_overdue,m.cet_ineffective]);
 const issueCount=grouped.every(x=>x!==undefined)?grouped.reduce<number>((a,x)=>a+(x||0),0):undefined;
 const run=async(action:()=>Promise<void>)=>{setBusy(true);setError('');try{await action()}catch(e){setError(e instanceof Error?e.message:'Operation failed')}finally{setBusy(false)}};
 const change=(key:string,action:'toggle'|'up'|'down'|'size')=>setItems(current=>{
  const next=current.map(x=>({...x})),i=next.findIndex(x=>x.widget_key===key);
  if(action==='toggle')return i<0?[...next,{widget_key:key,size:'compact'}]:next.filter(x=>x.widget_key!==key);
  if(i<0)return next;
  if(action==='size'){const sizes:WidgetSize[]=['compact','wide','full'];next[i].size=sizes[(sizes.indexOf(next[i].size)+1)%sizes.length];return next;}
  const to=i+(action==='up'?-1:1);if(to<0||to>=next.length)return next;[next[i],next[to]]=[next[to],next[i]];return next;
 });
 const availableWidgets=(data.catalog||Object.keys(WIDGET_NAMES).map(k=>({widget_key:k,name:WIDGET_NAMES[k]})))
  .filter(w=>can(targetForWidget(w.widget_key)));
 return <div className={"ne-shell"+(embedded?" ne-embedded":"")}>
  {!embedded&&<Sidebar permissions={permissions} onNavigate={onNavigate} onSignOut={onSignOut}/>}
  <main className="ne-main">
   {!embedded&&<header className="ne-topbar"><div className="ne-topbar-breadcrumb"><span>GRC WORKSPACE</span><b>/</b> Compliance Command Centre</div><div className="ne-topbar-right"><span className="ne-org">▦ Noventra · Malaysia</span><span className="ne-role-badge">{roleLabel||'Compliance user'}</span></div></header>}
   <div className="ne-main-inner">
    <div className="ne-heading"><div><span className="ne-overline">CONTROL CENTRE · REGULATORY COMPLIANCE</span><h1>GRC Command Centre</h1><p>Enterprise view of compliance, regulatory obligations and control performance.</p></div><div className="ne-heading-controls"><span className={'ne-live-marker'+(hasData?'':' offline')}>{previewMode?'SYNTHETIC PREVIEW':hasData?'LIVE AUTHORISED DATA':'DATA UNAVAILABLE'}</span><button type="button" className="ne-refresh" disabled={busy} onClick={()=>run(onRefresh)}>↻ Refresh</button></div></div>
    {error&&<div className="ne-error" role="alert">{error}</div>}
    {data.loadError&&<div className="ne-error" role="alert">Live dashboard metrics are unavailable. No fabricated figures are being substituted.</div>}
    {hasData&&<div className="ne-kpi-grid">
     <Kpi title="Regulatory Requirements" value={pretty(m.regulatory_total)} detail={pretty(m.regulatory_pending)+' pending review'} tone="emerald" symbol="▤" onClick={can('regulatory')?()=>onNavigate('regulatory'):undefined}/>
     <Kpi title="Gap Findings" value={pretty(m.gap_total)} detail={pretty(m.gap_pending)+' awaiting decision'} tone="green" symbol="✓" onClick={can('gap')?()=>onNavigate('gap'):undefined}/>
     <Kpi title="Open Remediation" value={pretty(m.actions_open)} detail={pretty(m.actions_overdue)+' overdue'} tone="amber" symbol="⚠" onClick={can('remediation')?()=>onNavigate('remediation'):undefined}/>
     <Kpi title="Pending Decisions" value={pretty(m.pending_decisions)} detail={issueCount===undefined?'Human review required':pretty(issueCount)+' total attention signals'} tone="rose" symbol="◷" onClick={can('gap')?()=>onNavigate('gap'):undefined}/>
    </div>}
    <div className="ne-viewbar"><div className="ne-segment" role="group" aria-label="Dashboard perspective">
     {(['data','cards','intelligence'] as ViewMode[]).map((v)=><button key={v} type="button" aria-pressed={view===v} className={view===v?'selected':''} onClick={()=>setView(v)}>{v==='data'?'▦ ':v==='cards'?'▤ ':'✧ '}{v==='data'?'Data View':v==='cards'?'Card View':'Intelligence View'}</button>)}
    </div><div className="ne-viewtools"><button type="button" onClick={()=>setEditing(!editing)} className="ne-config-btn">⚙ Customize</button></div></div>
    {editing&&<section className="ne-panel ne-customizer"><div className="ne-panel-head"><div><span className="ne-overline">MY DASHBOARD</span><h3>Customise layout and reporting period</h3></div></div>
     <div className="ne-filter-grid"><label>Layout name<input value={name} onChange={e=>setName(e.target.value)}/></label><label>Reporting period<select value={filters.period_days||365} onChange={e=>setFilters({...filters,period_days:+e.target.value})}>{[30,90,365,3650].map(d=><option key={d} value={d}>{d===3650?'All available':d+' days'}</option>)}</select></label><label>Business unit<input value={filters.business_unit||''} onChange={e=>setFilters({...filters,business_unit:e.target.value})}/></label></div>
     <div className="ne-options">{availableWidgets.map(w=><div className="ne-option" key={w.widget_key}><span>{w.name}</span><div><button type="button" onClick={()=>change(w.widget_key,'up')}>↑</button><button type="button" onClick={()=>change(w.widget_key,'down')}>↓</button><button type="button" onClick={()=>change(w.widget_key,'size')}>Size</button><button type="button" onClick={()=>change(w.widget_key,'toggle')}>{items.some(i=>i.widget_key===w.widget_key)?'Remove':'Add'}</button></div></div>)}</div>
     <div className="ne-custom-actions"><button type="button" disabled={busy} onClick={()=>run(()=>onApplyFilters(filters))}>Apply filters</button><button type="button" disabled={busy} className="ne-save" onClick={()=>run(async()=>{await onSave({name:name.trim()||'My dashboard',is_default:Boolean(data.active_layout?.is_default),items:items.filter(i=>availableWidgets.some(w=>w.widget_key===i.widget_key)),filters});setEditing(false)})}>Save layout</button></div>
    </section>}
    {!hasData?<section className="ne-panel ne-empty">Dashboard data is not available to display. Check your authorised connection or retry.</section>:
      view==='data'?<DataView data={data} documents={regulatoryDocuments} actions={remediationActions} onNavigate={onNavigate} can={can} previewMode={previewMode}/>:
      view==='cards'?<CardView data={data} documents={regulatoryDocuments} onNavigate={onNavigate} can={can}/>:
      <IntelligenceView relationships={relationships} onNavigate={onNavigate} can={can}/>}
    <div className="ne-ai-banner"><div className="ne-ai-symbol">✦</div><div><span className="ne-overline">NOVENTRA INTELLIGENCE</span><h3>Insight beyond the numbers.</h3><p>Explore connected regulatory requirements, evidence and findings through the existing governed intelligence workspace.</p></div>{can('ai')&&<button type="button" onClick={()=>onNavigate('ai')}>Open Intelligence ↗</button>}</div>
    {data.layouts?.length?<div className="ne-layout-select"><label>Saved layout <select value={data.active_layout?.id||''} onChange={e=>run(()=>onChangeLayout(e.target.value||null))}><option value="">Default</option>{data.layouts.map(l=><option key={l.id} value={l.id}>{l.name}</option>)}</select></label></div>:null}
    <footer className="ne-footer">NOVENTRA · POWERED BY AI <span>Data access follows assigned roles · Human approval remains mandatory</span></footer>
   </div>
  </main>
 </div>;
}
