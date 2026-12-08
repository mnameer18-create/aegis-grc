import React, { useState } from 'react';
import { createRoot } from 'react-dom/client';
import Dashboard from './Dashboard';
import type { DashboardData, DashboardProps } from './types';
import './dashboard.css';

const seed: DashboardData = {
  metrics: {regulatory_total:148,regulatory_pending:23,gap_total:42,gap_compliant:18,gap_partial:11,gap_non_compliant:13,
    gap_pending:7,actions_open:26,actions_closed:12,actions_overdue:6,evidence_pending:9,pending_decisions:14,
    cet_total:36,cet_reviewed:31,cet_ineffective:4,cet_score:86},
  trend:[{month:'Jul',findings:9,actions:4},{month:'Aug',findings:12,actions:6},{month:'Sep',findings:7,actions:8},{month:'Oct',findings:14,actions:10},{month:'Nov',findings:10,actions:9},{month:'Dec',findings:6,actions:5}],
  items:[
    {widget_key:'regulatory_requirements',size:'compact'},{widget_key:'gap_findings',size:'compact'},
    {widget_key:'remediation_actions',size:'compact'},{widget_key:'cet_effectiveness',size:'compact'},
    {widget_key:'pending_decisions',size:'wide'},{widget_key:'overdue_actions',size:'compact'},
    {widget_key:'evidence_review',size:'compact'},{widget_key:'compliance_trend',size:'wide'}
  ],
  filters:{period_days:365,business_unit:''},layouts:[],active_layout:null,loadError:false
};
function Preview(){
 const [data,setData]=useState(seed);
 const navigate: DashboardProps['onNavigate']=(p)=>window.alert('Preview only. In Noventra, this opens the '+p+' module.');
 const permissions=['page:home','page:regulatory','page:gap','page:remediation','page:cet','page:reminders','page:ai','page:reports'];
 return <Dashboard previewMode initialView={(['data','cards','intelligence'].includes(new URLSearchParams(window.location.search).get('mode')||'') ? new URLSearchParams(window.location.search).get('mode') : 'data') as 'data'|'cards'|'intelligence'} data={data} relationships={[
  {clause:{id:'c1',document_title:'Business Continuity Management',clause_number:'8.2',classification:'S'},finding:{id:'f1',regulatory_clause_id:'c1',finding_summary:'Annual BCM framework review',status:'pending_review',outcome:'partially_compliant'}},
  {clause:{id:'c2',document_title:'Risk Management in Technology',clause_number:'10.1',classification:'S'},finding:{id:'f2',regulatory_clause_id:'c2',finding_summary:'IT recovery test evidence',status:'confirmed',outcome:'non_compliant'}},
  {clause:{id:'c3',document_title:'Electronic Money',clause_number:'7.4',classification:'G'},finding:{id:'f3',regulatory_clause_id:'c3',finding_summary:'Operations procedure alignment',status:'pending_review',outcome:'partially_compliant'}}
 ]} permissions={permissions} roleLabel="Head of Compliance · Demo Organisation"
 onNavigate={navigate} onRefresh={async()=>{setData(d=>({...d,loadError:false}))}}
 onSave={async p=>{setData(d=>({...d,items:p.items,filters:p.filters,active_layout:{id:'preview',name:p.name}}))}}
 onChangeLayout={async()=>{}} onApplyFilters={async p=>{setData(d=>({...d,filters:p}))}}/>;
}
createRoot(document.getElementById('root')!).render(<React.StrictMode><Preview/></React.StrictMode>);
