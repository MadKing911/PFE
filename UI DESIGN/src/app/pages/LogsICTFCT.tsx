import { useState } from "react";
import {
  Upload, Search, Filter, Download, RefreshCw,
  CheckCircle, XCircle, ChevronDown, FileSpreadsheet, Eye
} from "lucide-react";

const ALL_LOGS = [
  { id: "LOG-3281", ref: "PCB-2847", topo: "TOPO-A12", testeur: "M. Benali", date: "28/12/2025", heure: "14:32", type: "ICT", resultat: "PASS", duree: "12.4s", defauts: 0 },
  { id: "LOG-3280", ref: "PCB-2846", topo: "TOPO-B07", testeur: "S. Amrani", date: "28/12/2025", heure: "14:18", type: "FCT", resultat: "FAIL", duree: "18.2s", defauts: 2 },
  { id: "LOG-3279", ref: "PCB-2845", topo: "TOPO-A12", testeur: "K. Oussama", date: "28/12/2025", heure: "13:55", type: "ICT", resultat: "FAIL", duree: "9.8s", defauts: 1 },
  { id: "LOG-3278", ref: "PCB-2844", topo: "TOPO-C03", testeur: "M. Benali", date: "28/12/2025", heure: "13:40", type: "ICT", resultat: "PASS", duree: "11.1s", defauts: 0 },
  { id: "LOG-3277", ref: "PCB-2843", topo: "TOPO-B07", testeur: "H. Rachid", date: "28/12/2025", heure: "13:22", type: "FCT", resultat: "PASS", duree: "22.5s", defauts: 0 },
  { id: "LOG-3276", ref: "PCB-2842", topo: "TOPO-D01", testeur: "S. Amrani", date: "27/12/2025", heure: "16:10", type: "ICT", resultat: "PASS", duree: "10.3s", defauts: 0 },
  { id: "LOG-3275", ref: "PCB-2841", topo: "TOPO-A12", testeur: "K. Oussama", date: "27/12/2025", heure: "15:48", type: "ICT", resultat: "FAIL", duree: "8.9s", defauts: 3 },
  { id: "LOG-3274", ref: "PCB-2840", topo: "TOPO-C03", testeur: "H. Rachid", date: "27/12/2025", heure: "15:30", type: "FCT", resultat: "PASS", duree: "19.7s", defauts: 0 },
  { id: "LOG-3273", ref: "PCB-2839", topo: "TOPO-B07", testeur: "M. Benali", date: "27/12/2025", heure: "15:12", type: "ICT", resultat: "PASS", duree: "13.2s", defauts: 0 },
  { id: "LOG-3272", ref: "PCB-2838", topo: "TOPO-D01", testeur: "S. Amrani", date: "27/12/2025", heure: "14:55", type: "FCT", resultat: "FAIL", duree: "20.1s", defauts: 1 },
  { id: "LOG-3271", ref: "PCB-2837", topo: "TOPO-A12", testeur: "M. Benali", date: "26/12/2025", heure: "11:30", type: "ICT", resultat: "PASS", duree: "11.8s", defauts: 0 },
  { id: "LOG-3270", ref: "PCB-2836", topo: "TOPO-C03", testeur: "K. Oussama", date: "26/12/2025", heure: "10:45", type: "ICT", resultat: "FAIL", duree: "7.2s", defauts: 2 },
];

const TOPOS = ["Tous", "TOPO-A12", "TOPO-B07", "TOPO-C03", "TOPO-D01"];
const TESTEURS = ["Tous", "M. Benali", "S. Amrani", "K. Oussama", "H. Rachid"];
const TYPES = ["Tous", "ICT", "FCT"];
const RESULTATS = ["Tous", "PASS", "FAIL"];

export function LogsICTFCT() {
  const [search, setSearch] = useState("");
  const [topo, setTopo] = useState("Tous");
  const [testeur, setTesteur] = useState("Tous");
  const [type, setType] = useState("Tous");
  const [resultat, setResultat] = useState("Tous");
  const [showImport, setShowImport] = useState(false);
  const [dragging, setDragging] = useState(false);
  const [selectedLog, setSelectedLog] = useState<string | null>(null);

  const filtered = ALL_LOGS.filter(l => {
    if (search && !l.ref.toLowerCase().includes(search.toLowerCase()) && !l.id.toLowerCase().includes(search.toLowerCase())) return false;
    if (topo !== "Tous" && l.topo !== topo) return false;
    if (testeur !== "Tous" && l.testeur !== testeur) return false;
    if (type !== "Tous" && l.type !== type) return false;
    if (resultat !== "Tous" && l.resultat !== resultat) return false;
    return true;
  });

  const selectedDetail = ALL_LOGS.find(l => l.id === selectedLog);

  return (
    <div className="space-y-5 max-w-7xl mx-auto">
      {/* Top bar */}
      <div className="flex items-center justify-between gap-4 flex-wrap">
        <div className="flex items-center gap-3 flex-wrap">
          {/* Search */}
          <div className="relative">
            <Search className="absolute left-3 top-1/2 -translate-y-1/2 w-3.5 h-3.5 text-slate-400" />
            <input
              value={search}
              onChange={e => setSearch(e.target.value)}
              placeholder="Rechercher par référence..."
              className="bg-slate-900 border border-slate-700 rounded-lg pl-9 pr-4 py-2 text-sm text-slate-200 placeholder-slate-500 focus:outline-none focus:border-blue-500 w-56"
            />
          </div>
          {/* Filters */}
          {[
            { label: "Topo", options: TOPOS, val: topo, set: setTopo },
            { label: "Testeur", options: TESTEURS, val: testeur, set: setTesteur },
            { label: "Type", options: TYPES, val: type, set: setType },
            { label: "Résultat", options: RESULTATS, val: resultat, set: setResultat },
          ].map(f => (
            <div key={f.label} className="relative">
              <select
                value={f.val}
                onChange={e => f.set(e.target.value)}
                className="appearance-none bg-slate-900 border border-slate-700 rounded-lg px-3 pr-8 py-2 text-sm text-slate-300 focus:outline-none focus:border-blue-500 cursor-pointer"
              >
                {f.options.map(o => <option key={o}>{o}</option>)}
              </select>
              <ChevronDown className="absolute right-2 top-1/2 -translate-y-1/2 w-3.5 h-3.5 text-slate-400 pointer-events-none" />
            </div>
          ))}
        </div>
        <div className="flex items-center gap-2">
          <button className="flex items-center gap-2 px-3 py-2 bg-slate-800 hover:bg-slate-700 border border-slate-700 rounded-lg text-slate-300 text-sm transition-colors">
            <Download className="w-4 h-4" /> Exporter
          </button>
          <button
            onClick={() => setShowImport(!showImport)}
            className="flex items-center gap-2 px-4 py-2 bg-blue-600 hover:bg-blue-500 rounded-lg text-white text-sm transition-colors font-medium"
          >
            <Upload className="w-4 h-4" /> Importer logs
          </button>
        </div>
      </div>

      {/* Import zone */}
      {showImport && (
        <div
          onDragOver={e => { e.preventDefault(); setDragging(true); }}
          onDragLeave={() => setDragging(false)}
          onDrop={e => { e.preventDefault(); setDragging(false); setShowImport(false); }}
          className={`border-2 border-dashed rounded-xl p-8 text-center transition-all ${dragging ? "border-blue-400 bg-blue-500/5" : "border-slate-700 bg-slate-900/50"}`}
        >
          <FileSpreadsheet className="w-10 h-10 text-slate-500 mx-auto mb-3" />
          <p className="text-slate-300 font-medium">Déposer les fichiers ici</p>
          <p className="text-slate-500 text-sm mt-1">Formats acceptés : CSV, Excel (.xlsx), TXT</p>
          <button className="mt-4 px-4 py-2 bg-blue-600 hover:bg-blue-500 text-white rounded-lg text-sm transition-colors font-medium">
            Parcourir les fichiers
          </button>
        </div>
      )}

      {/* Stats strip */}
      <div className="grid grid-cols-4 gap-3">
        {[
          { label: "Total filtrés", val: filtered.length, color: "text-slate-200" },
          { label: "PASS", val: filtered.filter(l => l.resultat === "PASS").length, color: "text-green-400" },
          { label: "FAIL", val: filtered.filter(l => l.resultat === "FAIL").length, color: "text-red-400" },
          { label: "Taux PASS", val: filtered.length ? `${Math.round(filtered.filter(l => l.resultat === "PASS").length / filtered.length * 100)}%` : "—", color: "text-blue-400" },
        ].map(s => (
          <div key={s.label} className="bg-slate-900 border border-slate-800 rounded-lg p-3 text-center">
            <p className={`text-xl font-bold ${s.color}`}>{s.val}</p>
            <p className="text-slate-500 text-xs mt-0.5">{s.label}</p>
          </div>
        ))}
      </div>

      {/* Table + Detail */}
      <div className="flex gap-4">
        <div className={`flex-1 bg-slate-900 border border-slate-800 rounded-xl overflow-hidden ${selectedLog ? "min-w-0" : ""}`}>
          <div className="overflow-x-auto">
            <table className="w-full">
              <thead>
                <tr className="border-b border-slate-800 bg-slate-800/50">
                  {["ID Log", "Référence", "Topo/Repère", "Testeur", "Date", "Type", "Durée", "Résultat", "Défauts", ""].map(h => (
                    <th key={h} className="text-left text-slate-400 px-4 py-3 whitespace-nowrap" style={{ fontSize: "0.75rem" }}>{h}</th>
                  ))}
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-800">
                {filtered.map(log => (
                  <tr
                    key={log.id}
                    className={`hover:bg-slate-800/50 transition-colors cursor-pointer ${selectedLog === log.id ? "bg-blue-600/10 border-l-2 border-blue-500" : ""}`}
                    onClick={() => setSelectedLog(selectedLog === log.id ? null : log.id)}
                  >
                    <td className="px-4 py-3 text-slate-400 text-xs font-mono">{log.id}</td>
                    <td className="px-4 py-3 text-slate-200 text-sm font-medium">{log.ref}</td>
                    <td className="px-4 py-3 text-slate-400 text-sm">{log.topo}</td>
                    <td className="px-4 py-3 text-slate-400 text-sm">{log.testeur}</td>
                    <td className="px-4 py-3 text-slate-500 text-xs whitespace-nowrap">{log.date} {log.heure}</td>
                    <td className="px-4 py-3">
                      <span className={`text-xs px-2 py-0.5 rounded font-medium ${log.type === "ICT" ? "bg-blue-500/10 text-blue-400" : "bg-violet-500/10 text-violet-400"}`}>{log.type}</span>
                    </td>
                    <td className="px-4 py-3 text-slate-400 text-sm">{log.duree}</td>
                    <td className="px-4 py-3">
                      <span className={`flex items-center gap-1.5 text-xs font-bold w-fit ${log.resultat === "PASS" ? "text-green-400" : "text-red-400"}`}>
                        {log.resultat === "PASS" ? <CheckCircle className="w-3.5 h-3.5" /> : <XCircle className="w-3.5 h-3.5" />}
                        {log.resultat}
                      </span>
                    </td>
                    <td className="px-4 py-3">
                      {log.defauts > 0 ? (
                        <span className="bg-red-500/10 text-red-400 text-xs px-2 py-0.5 rounded-full">{log.defauts}</span>
                      ) : (
                        <span className="text-slate-600 text-xs">—</span>
                      )}
                    </td>
                    <td className="px-4 py-3">
                      <button className="p-1 rounded text-slate-500 hover:text-blue-400 transition-colors">
                        <Eye className="w-4 h-4" />
                      </button>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
            {filtered.length === 0 && (
              <div className="text-center py-12 text-slate-500">Aucun log ne correspond aux filtres sélectionnés.</div>
            )}
          </div>
          <div className="px-4 py-3 border-t border-slate-800 flex items-center justify-between">
            <p className="text-slate-500 text-xs">{filtered.length} résultats</p>
            <div className="flex items-center gap-2">
              {[1, 2, 3].map(p => (
                <button key={p} className={`w-7 h-7 rounded text-xs transition-colors ${p === 1 ? "bg-blue-600 text-white" : "text-slate-400 hover:bg-slate-800"}`}>{p}</button>
              ))}
            </div>
          </div>
        </div>

        {/* Detail panel */}
        {selectedDetail && (
          <div className="w-72 bg-slate-900 border border-slate-800 rounded-xl p-5 flex-shrink-0 self-start">
            <div className="flex items-center justify-between mb-4">
              <h3 className="text-white font-semibold text-sm">Détail du log</h3>
              <button onClick={() => setSelectedLog(null)} className="text-slate-500 hover:text-slate-300 text-xs">✕</button>
            </div>
            <div className="space-y-3">
              {[
                { label: "ID", val: selectedDetail.id },
                { label: "Référence", val: selectedDetail.ref },
                { label: "Topo/Repère", val: selectedDetail.topo },
                { label: "Testeur", val: selectedDetail.testeur },
                { label: "Date", val: `${selectedDetail.date} ${selectedDetail.heure}` },
                { label: "Type de test", val: selectedDetail.type },
                { label: "Durée", val: selectedDetail.duree },
                { label: "Nombre de défauts", val: selectedDetail.defauts.toString() },
              ].map(item => (
                <div key={item.label} className="flex justify-between items-center border-b border-slate-800 pb-2">
                  <span className="text-slate-500 text-xs">{item.label}</span>
                  <span className="text-slate-200 text-xs font-medium">{item.val}</span>
                </div>
              ))}
              <div className="flex justify-between items-center">
                <span className="text-slate-500 text-xs">Résultat</span>
                <span className={`text-xs font-bold px-2 py-0.5 rounded ${selectedDetail.resultat === "PASS" ? "bg-green-500/10 text-green-400" : "bg-red-500/10 text-red-400"}`}>
                  {selectedDetail.resultat}
                </span>
              </div>
            </div>
            <div className="mt-4 space-y-2">
              <button className="w-full flex items-center justify-center gap-2 py-2 bg-blue-600/10 border border-blue-500/20 text-blue-400 rounded-lg text-xs hover:bg-blue-600/20 transition-colors">
                <Download className="w-3.5 h-3.5" /> Télécharger le log
              </button>
              {selectedDetail.resultat === "FAIL" && (
                <button className="w-full flex items-center justify-center gap-2 py-2 bg-orange-500/10 border border-orange-500/20 text-orange-400 rounded-lg text-xs hover:bg-orange-500/20 transition-colors">
                  Lancer le diagnostic
                </button>
              )}
            </div>
          </div>
        )}
      </div>
    </div>
  );
}
