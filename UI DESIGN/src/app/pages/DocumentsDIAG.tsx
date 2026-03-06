import { useState } from "react";
import {
  FileText, Download, Eye, Plus, CheckCircle, Clock, Archive,
  FolderOpen, RefreshCw, FileSpreadsheet, Printer
} from "lucide-react";

const DOCUMENTS = [
  { id: "DOC-0441", nom: "Rapport DIAG ICT – PCB-2846", type: "DIAG ICT", topo: "TOPO-B07", testeur: "S. Amrani", date: "28/12/2025", statut: "Généré", taille: "1.2 MB", format: "PDF" },
  { id: "DOC-0440", nom: "Fiche de non-conformité – PCB-2845", type: "Fiche NC", topo: "TOPO-A12", testeur: "K. Oussama", date: "28/12/2025", statut: "Généré", taille: "0.8 MB", format: "PDF" },
  { id: "DOC-0439", nom: "Rapport DIAG FCT – PCB-2838", type: "DIAG FCT", topo: "TOPO-D01", testeur: "S. Amrani", date: "27/12/2025", statut: "Généré", taille: "1.5 MB", format: "PDF" },
  { id: "DOC-0438", nom: "Synthèse hebdomadaire S52", type: "Synthèse", topo: "Tous", testeur: "Auto", date: "27/12/2025", statut: "Généré", taille: "3.2 MB", format: "Excel" },
  { id: "DOC-0437", nom: "Rapport DIAG ICT – PCB-2841", type: "DIAG ICT", topo: "TOPO-A12", testeur: "K. Oussama", date: "27/12/2025", statut: "Généré", taille: "1.1 MB", format: "PDF" },
  { id: "DOC-0436", nom: "Rapport de test journalier 27/12", type: "Synthèse", topo: "Tous", testeur: "Auto", date: "27/12/2025", statut: "En cours", taille: "—", format: "PDF" },
  { id: "DOC-0435", nom: "Fiche de non-conformité – PCB-2836", type: "Fiche NC", topo: "TOPO-C03", testeur: "K. Oussama", date: "26/12/2025", statut: "Archivé", taille: "0.9 MB", format: "PDF" },
];

const MODELES = [
  { id: "TPL-01", nom: "Rapport DIAG ICT", desc: "Rapport complet de diagnostic In-Circuit Test", icon: FileText, color: "text-blue-400", bg: "bg-blue-500/10" },
  { id: "TPL-02", nom: "Rapport DIAG FCT", desc: "Rapport de diagnostic Functional Circuit Test", icon: FileText, color: "text-violet-400", bg: "bg-violet-500/10" },
  { id: "TPL-03", nom: "Fiche de Non-Conformité", desc: "Document de déclaration de défaut produit", icon: FileText, color: "text-red-400", bg: "bg-red-500/10" },
  { id: "TPL-04", nom: "Synthèse Hebdomadaire", desc: "Tableau de bord récapitulatif de la semaine", icon: FileSpreadsheet, color: "text-green-400", bg: "bg-green-500/10" },
  { id: "TPL-05", nom: "Rapport Qualité Mensuel", desc: "Analyse mensuelle des indicateurs qualité", icon: FileSpreadsheet, color: "text-amber-400", bg: "bg-amber-500/10" },
];

const statutStyle: Record<string, string> = {
  "Généré": "bg-green-500/10 text-green-400 border border-green-500/20",
  "En cours": "bg-amber-500/10 text-amber-400 border border-amber-500/20",
  "Archivé": "bg-slate-500/10 text-slate-400 border border-slate-600",
};

const statutIcon: Record<string, any> = {
  "Généré": CheckCircle,
  "En cours": Clock,
  "Archivé": Archive,
};

export function DocumentsDIAG() {
  const [search, setSearch] = useState("");
  const [filter, setFilter] = useState("Tous");
  const [showGenerate, setShowGenerate] = useState(false);
  const [selectedTpl, setSelectedTpl] = useState<string | null>(null);
  const [generating, setGenerating] = useState(false);
  const [generated, setGenerated] = useState(false);

  const filtered = DOCUMENTS.filter(d => {
    if (search && !d.nom.toLowerCase().includes(search.toLowerCase())) return false;
    if (filter !== "Tous" && d.type !== filter) return false;
    return true;
  });

  const handleGenerate = () => {
    if (!selectedTpl) return;
    setGenerating(true);
    setTimeout(() => {
      setGenerating(false);
      setGenerated(true);
      setTimeout(() => { setGenerated(false); setShowGenerate(false); setSelectedTpl(null); }, 2000);
    }, 2000);
  };

  return (
    <div className="space-y-5 max-w-7xl mx-auto">
      {/* Summary */}
      <div className="grid grid-cols-2 sm:grid-cols-4 gap-3">
        {[
          { label: "Total documents", val: DOCUMENTS.length, color: "text-slate-200" },
          { label: "Générés", val: DOCUMENTS.filter(d => d.statut === "Générée" || d.statut === "Généré").length, color: "text-green-400" },
          { label: "En cours", val: DOCUMENTS.filter(d => d.statut === "En cours").length, color: "text-amber-400" },
          { label: "Archivés", val: DOCUMENTS.filter(d => d.statut === "Archivé").length, color: "text-slate-400" },
        ].map(s => (
          <div key={s.label} className="bg-slate-900 border border-slate-800 rounded-xl p-4 text-center">
            <p className={`text-2xl font-bold ${s.color}`}>{s.val}</p>
            <p className="text-slate-500 text-xs mt-0.5">{s.label}</p>
          </div>
        ))}
      </div>

      {/* Controls */}
      <div className="flex items-center justify-between gap-3 flex-wrap">
        <div className="flex items-center gap-2">
          <input
            value={search}
            onChange={e => setSearch(e.target.value)}
            placeholder="Rechercher un document..."
            className="bg-slate-900 border border-slate-700 rounded-lg px-3 py-2 text-sm text-slate-200 placeholder-slate-500 focus:outline-none focus:border-blue-500 w-60"
          />
          <select
            value={filter}
            onChange={e => setFilter(e.target.value)}
            className="appearance-none bg-slate-900 border border-slate-700 rounded-lg px-3 py-2 text-sm text-slate-300 focus:outline-none focus:border-blue-500"
          >
            {["Tous", "DIAG ICT", "DIAG FCT", "Fiche NC", "Synthèse"].map(o => <option key={o}>{o}</option>)}
          </select>
        </div>
        <button
          onClick={() => setShowGenerate(true)}
          className="flex items-center gap-2 px-4 py-2 bg-blue-600 hover:bg-blue-500 rounded-lg text-white text-sm transition-colors font-medium"
        >
          <Plus className="w-4 h-4" /> Générer un document
        </button>
      </div>

      {/* Generate Modal */}
      {showGenerate && (
        <div className="fixed inset-0 bg-black/60 flex items-center justify-center z-50 p-4">
          <div className="bg-slate-900 border border-slate-700 rounded-2xl p-6 w-full max-w-xl">
            <div className="flex items-center justify-between mb-5">
              <h3 className="text-white font-semibold text-lg">Générer un nouveau document</h3>
              <button onClick={() => { setShowGenerate(false); setSelectedTpl(null); setGenerated(false); }} className="text-slate-400 hover:text-slate-200">✕</button>
            </div>

            {generated ? (
              <div className="text-center py-8">
                <CheckCircle className="w-12 h-12 text-green-400 mx-auto mb-3" />
                <p className="text-green-400 font-semibold text-lg">Document généré avec succès !</p>
                <p className="text-slate-400 text-sm mt-1">Disponible dans la liste ci-dessous.</p>
              </div>
            ) : (
              <>
                <p className="text-slate-400 text-sm mb-4">Sélectionnez un modèle :</p>
                <div className="grid grid-cols-1 gap-2 mb-5">
                  {MODELES.map(m => {
                    const Icon = m.icon;
                    return (
                      <button
                        key={m.id}
                        onClick={() => setSelectedTpl(m.id)}
                        className={`flex items-center gap-3 p-3 rounded-xl border transition-all text-left ${selectedTpl === m.id ? "border-blue-500 bg-blue-600/10" : "border-slate-700 hover:border-slate-600 bg-slate-800/50"}`}
                      >
                        <div className={`w-9 h-9 rounded-lg flex items-center justify-center flex-shrink-0 ${m.bg}`}>
                          <Icon className={`w-5 h-5 ${m.color}`} />
                        </div>
                        <div>
                          <p className="text-slate-200 text-sm font-medium">{m.nom}</p>
                          <p className="text-slate-500" style={{ fontSize: "0.72rem" }}>{m.desc}</p>
                        </div>
                        {selectedTpl === m.id && <CheckCircle className="w-4 h-4 text-blue-400 ml-auto" />}
                      </button>
                    );
                  })}
                </div>
                <div className="flex gap-3 pt-4 border-t border-slate-800">
                  <button onClick={() => setShowGenerate(false)} className="flex-1 py-2 border border-slate-700 rounded-lg text-slate-400 text-sm hover:bg-slate-800 transition-colors">
                    Annuler
                  </button>
                  <button
                    onClick={handleGenerate}
                    disabled={!selectedTpl || generating}
                    className="flex-1 py-2 bg-blue-600 hover:bg-blue-500 disabled:opacity-50 disabled:cursor-not-allowed rounded-lg text-white text-sm font-medium transition-colors flex items-center justify-center gap-2"
                  >
                    {generating ? <><RefreshCw className="w-4 h-4 animate-spin" /> Génération...</> : "Générer"}
                  </button>
                </div>
              </>
            )}
          </div>
        </div>
      )}

      {/* Documents table */}
      <div className="bg-slate-900 border border-slate-800 rounded-xl overflow-hidden">
        <div className="overflow-x-auto">
          <table className="w-full">
            <thead>
              <tr className="border-b border-slate-800 bg-slate-800/50">
                {["ID", "Document", "Type", "Topo", "Testeur", "Date", "Statut", "Taille", ""].map(h => (
                  <th key={h} className="text-left text-slate-400 px-4 py-3 whitespace-nowrap" style={{ fontSize: "0.75rem" }}>{h}</th>
                ))}
              </tr>
            </thead>
            <tbody className="divide-y divide-slate-800">
              {filtered.map(doc => {
                const StatutIcon = statutIcon[doc.statut];
                return (
                  <tr key={doc.id} className="hover:bg-slate-800/40 transition-colors">
                    <td className="px-4 py-3 text-slate-500 text-xs font-mono">{doc.id}</td>
                    <td className="px-4 py-3">
                      <div className="flex items-center gap-2.5">
                        <div className={`w-7 h-7 rounded-lg flex items-center justify-center flex-shrink-0 ${doc.format === "PDF" ? "bg-red-500/10" : "bg-green-500/10"}`}>
                          {doc.format === "PDF" ? <FileText className="w-4 h-4 text-red-400" /> : <FileSpreadsheet className="w-4 h-4 text-green-400" />}
                        </div>
                        <span className="text-slate-200 text-sm">{doc.nom}</span>
                      </div>
                    </td>
                    <td className="px-4 py-3">
                      <span className="text-xs px-2 py-0.5 rounded bg-slate-800 text-slate-300">{doc.type}</span>
                    </td>
                    <td className="px-4 py-3 text-slate-400 text-xs font-mono">{doc.topo}</td>
                    <td className="px-4 py-3 text-slate-400 text-sm">{doc.testeur}</td>
                    <td className="px-4 py-3 text-slate-500 text-xs">{doc.date}</td>
                    <td className="px-4 py-3">
                      <div className={`flex items-center gap-1.5 text-xs font-medium w-fit px-2.5 py-1 rounded-full ${statutStyle[doc.statut]}`}>
                        <StatutIcon className="w-3.5 h-3.5" />
                        {doc.statut}
                      </div>
                    </td>
                    <td className="px-4 py-3 text-slate-500 text-xs">{doc.taille}</td>
                    <td className="px-4 py-3">
                      {doc.statut !== "En cours" && (
                        <div className="flex items-center gap-1">
                          <button className="p-1.5 rounded text-slate-500 hover:text-blue-400 transition-colors" title="Aperçu">
                            <Eye className="w-4 h-4" />
                          </button>
                          <button className="p-1.5 rounded text-slate-500 hover:text-green-400 transition-colors" title="Télécharger">
                            <Download className="w-4 h-4" />
                          </button>
                          <button className="p-1.5 rounded text-slate-500 hover:text-slate-300 transition-colors" title="Imprimer">
                            <Printer className="w-4 h-4" />
                          </button>
                        </div>
                      )}
                    </td>
                  </tr>
                );
              })}
            </tbody>
          </table>
        </div>
        <div className="px-4 py-3 border-t border-slate-800">
          <p className="text-slate-500 text-xs">{filtered.length} document(s) affiché(s)</p>
        </div>
      </div>

      {/* Templates */}
      <div className="bg-slate-900 border border-slate-800 rounded-xl p-5">
        <h2 className="text-white font-semibold mb-4">Modèles disponibles</h2>
        <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-3">
          {MODELES.map(m => {
            const Icon = m.icon;
            return (
              <div key={m.id} className="flex items-center gap-3 p-4 bg-slate-800/60 border border-slate-700 rounded-xl hover:border-slate-600 transition-colors">
                <div className={`w-10 h-10 rounded-xl flex items-center justify-center flex-shrink-0 ${m.bg}`}>
                  <Icon className={`w-5 h-5 ${m.color}`} />
                </div>
                <div className="flex-1 min-w-0">
                  <p className="text-slate-200 text-sm font-medium truncate">{m.nom}</p>
                  <p className="text-slate-500 truncate" style={{ fontSize: "0.7rem" }}>{m.desc}</p>
                </div>
                <button
                  onClick={() => { setSelectedTpl(m.id); setShowGenerate(true); }}
                  className="flex-shrink-0 px-2.5 py-1 bg-blue-600/20 text-blue-400 rounded-lg hover:bg-blue-600/30 transition-colors text-xs"
                >
                  Générer
                </button>
              </div>
            );
          })}
        </div>
      </div>
    </div>
  );
}
