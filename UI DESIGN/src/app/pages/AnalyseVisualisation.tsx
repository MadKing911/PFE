import { useEffect, useMemo, useRef, useState } from "react";
import {
  ScatterChart, Scatter, XAxis, YAxis, CartesianGrid,
  Tooltip, ResponsiveContainer, ReferenceLine, Legend,
  LineChart, Line
} from "recharts";
import { Download, Filter, ChevronDown, TrendingUp, BarChart2, Upload, LoaderCircle } from "lucide-react";
import { toast } from "sonner";
import { fetchSavedLogs, uploadLogsToDatabase } from "../lib/api";

// Generate mock scatter data for ICT measurements
function genScatter(count: number, centerX: number, centerY: number, spread: number, pass: boolean) {
  return Array.from({ length: count }, (_, i) => ({
    id: i,
    x: +(centerX + (Math.random() - 0.5) * spread * 2).toFixed(3),
    y: +(centerY + (Math.random() - 0.5) * spread * 2).toFixed(3),
    resultat: pass ? "PASS" : Math.random() > 0.7 ? "FAIL" : "PASS",
  }));
}

const TOPO_DATA: Record<string, { label: string; unite: string; min: number; max: number; nominal: number; data: any[] }> = {
  "TOPO-A12": {
    label: "Résistance R14", unite: "Ω", min: 95, max: 105, nominal: 100,
    data: [
      ...genScatter(60, 100, 100, 3, true),
      ...genScatter(8, 108, 100, 2, false),
    ]
  },
  "TOPO-B07": {
    label: "Condensateur C3", unite: "µF", min: 9.5, max: 10.5, nominal: 10,
    data: [
      ...genScatter(55, 10, 10, 0.3, true),
      ...genScatter(6, 9.1, 10, 0.2, false),
    ]
  },
  "TOPO-C03": {
    label: "Tension VCC", unite: "V", min: 4.85, max: 5.15, nominal: 5,
    data: [
      ...genScatter(70, 5.0, 5.0, 0.1, true),
      ...genScatter(4, 4.7, 5.0, 0.05, false),
    ]
  },
  "TOPO-D01": {
    label: "Diode D2 (courant)", unite: "mA", min: 18, max: 22, nominal: 20,
    data: [
      ...genScatter(65, 20, 20, 1, true),
      ...genScatter(7, 24, 20, 0.5, false),
    ]
  },
};

const TESTEURS = ["Tous", "M. Benali", "S. Amrani", "K. Oussama", "H. Rachid"];
const PERIODES = ["7 derniers jours", "30 derniers jours", "Ce mois", "Ce trimestre"];

const trendData = Array.from({ length: 20 }, (_, i) => ({
  test: i + 1,
  valeur: +(100 + Math.sin(i * 0.4) * 3 + (Math.random() - 0.5) * 2).toFixed(2),
  lim_sup: 105,
  lim_inf: 95,
  nominal: 100,
}));

const CustomScatterTooltip = ({ active, payload }: any) => {
  if (active && payload && payload.length) {
    const d = payload[0]?.payload;
    return (
      <div className="bg-slate-800 border border-slate-700 rounded-lg px-3 py-2 text-xs">
        <p className={`font-bold mb-1 ${d?.resultat === "PASS" ? "text-green-400" : "text-red-400"}`}>{d?.resultat}</p>
        <p className="text-slate-300">X: {d?.x}</p>
        <p className="text-slate-300">Y: {d?.y}</p>
      </div>
    );
  }
  return null;
};

export function AnalyseVisualisation() {
  const fileInputRef = useRef<HTMLInputElement | null>(null);
  const [topo, setTopo] = useState("TOPO-A12");
  const [testeur, setTesteur] = useState("Tous");
  const [periode, setPeriode] = useState("30 derniers jours");
  const [view, setView] = useState<"scatter" | "trend">("scatter");
  const [uploading, setUploading] = useState(false);
  const [totalLogs, setTotalLogs] = useState(0);

  const topoInfo = TOPO_DATA[topo];
  const passData = topoInfo.data.filter(d => d.resultat === "PASS");
  const failData = topoInfo.data.filter(d => d.resultat === "FAIL");
  const passRate = Math.round(passData.length / topoInfo.data.length * 100);

  const stats = useMemo(() => {
    const vals = topoInfo.data.map(d => d.x);
    const mean = vals.reduce((a, b) => a + b, 0) / vals.length;
    const std = Math.sqrt(vals.map(v => (v - mean) ** 2).reduce((a, b) => a + b, 0) / vals.length);
    const min = Math.min(...vals);
    const max = Math.max(...vals);
    return { mean: mean.toFixed(3), std: std.toFixed(3), min: min.toFixed(3), max: max.toFixed(3) };
  }, [topo]);

  async function refreshLogCount() {
    try {
      const response = await fetchSavedLogs(1, 0);
      setTotalLogs(response.totalLogs);
    } catch (_) {
      setTotalLogs(0);
    }
  }

  useEffect(() => {
    void refreshLogCount();
  }, []);

  async function handleAnalyseFiles(files: File[]) {
    if (!files.length) return;

    setUploading(true);
    const loadingToastId = toast.loading("Import analyse en cours", {
      description: "Les fichiers sont envoyes a la base de donnees avant analyse.",
      duration: Infinity,
    });

    try {
      const response = await uploadLogsToDatabase(files);
      await refreshLogCount();
      toast.success("Import termine", {
        id: loadingToastId,
        description: `${response.insertedCount} ajoutes en base${response.skippedCount ? ` • ${response.skippedCount} ignores` : ""}`,
      });
    } catch (error) {
      const message = error instanceof Error ? error.message : "Impossible d'ajouter les logs";
      toast.error("Import echoue", {
        id: loadingToastId,
        description: message,
      });
    } finally {
      setUploading(false);
      if (fileInputRef.current) {
        fileInputRef.current.value = "";
      }
    }
  }

  return (
    <div className="space-y-5 max-w-7xl mx-auto">
      <input
        ref={fileInputRef}
        type="file"
        multiple
        accept=".log,.txt,.csv"
        className="hidden"
        onChange={(e) => void handleAnalyseFiles(Array.from(e.target.files || []))}
      />

      {/* Controls */}
      <div className="flex items-center justify-between gap-4 flex-wrap bg-slate-900 border border-slate-800 rounded-xl p-4">
        <div className="flex items-center gap-2 flex-wrap">
          <Filter className="w-4 h-4 text-slate-400" />
          {[
            { label: "Topo/Repère", options: Object.keys(TOPO_DATA), val: topo, set: setTopo },
            { label: "Testeur", options: TESTEURS, val: testeur, set: setTesteur },
            { label: "Période", options: PERIODES, val: periode, set: setPeriode },
          ].map(f => (
            <div key={f.label} className="relative">
              <select
                value={f.val}
                onChange={e => f.set(e.target.value)}
                className="appearance-none bg-slate-800 border border-slate-700 rounded-lg px-3 pr-8 py-2 text-sm text-slate-300 focus:outline-none focus:border-blue-500 cursor-pointer"
              >
                {f.options.map(o => <option key={o}>{o}</option>)}
              </select>
              <ChevronDown className="absolute right-2 top-1/2 -translate-y-1/2 w-3.5 h-3.5 text-slate-400 pointer-events-none" />
            </div>
          ))}
        </div>
        <div className="flex items-center gap-2">
          <div className="flex items-center gap-2 px-3 py-2 bg-emerald-500/10 border border-emerald-500/20 rounded-lg text-emerald-300 text-sm">
            <span className="inline-flex h-2 w-2 rounded-full bg-emerald-400" />
            <span>{totalLogs} logs importes</span>
          </div>
          <button
            onClick={() => fileInputRef.current?.click()}
            disabled={uploading}
            className="flex items-center gap-2 px-3 py-2 bg-blue-600 hover:bg-blue-500 disabled:opacity-60 disabled:cursor-not-allowed rounded-lg text-white text-sm transition-colors"
          >
            {uploading ? <LoaderCircle className="w-4 h-4 animate-spin" /> : <Upload className="w-4 h-4" />}
            {uploading ? "Import en cours..." : "Select files to analyse"}
          </button>
          {/* View toggle */}
          <div className="flex bg-slate-800 rounded-lg p-0.5 border border-slate-700">
            <button
              onClick={() => setView("scatter")}
              className={`flex items-center gap-1.5 px-3 py-1.5 rounded-md text-xs font-medium transition-colors ${view === "scatter" ? "bg-blue-600 text-white" : "text-slate-400 hover:text-slate-200"}`}
            >
              <BarChart2 className="w-3.5 h-3.5" /> Nuage de points
            </button>
            <button
              onClick={() => setView("trend")}
              className={`flex items-center gap-1.5 px-3 py-1.5 rounded-md text-xs font-medium transition-colors ${view === "trend" ? "bg-blue-600 text-white" : "text-slate-400 hover:text-slate-200"}`}
            >
              <TrendingUp className="w-3.5 h-3.5" /> Tendance
            </button>
          </div>
          <button className="flex items-center gap-2 px-3 py-2 bg-slate-800 hover:bg-slate-700 border border-slate-700 rounded-lg text-slate-300 text-sm transition-colors">
            <Download className="w-4 h-4" /> Exporter
          </button>
        </div>
      </div>

      <div className="flex items-center justify-between rounded-xl border border-slate-800 bg-slate-900/70 px-4 py-3">
        <p className="text-slate-400 text-sm">
          Les fichiers choisis pour l'analyse sont aussi sauvegardes dans la base de donnees.
        </p>
        <p className="text-emerald-300 text-sm font-medium">{totalLogs} fichiers actuellement importes</p>
      </div>

      {/* Stats band */}
      <div className="grid grid-cols-2 sm:grid-cols-4 gap-3">
        {[
          { label: "Taux PASS", val: `${passRate}%`, color: passRate >= 90 ? "text-green-400" : passRate >= 80 ? "text-amber-400" : "text-red-400" },
          { label: "Moyenne", val: stats.mean + " " + topoInfo.unite, color: "text-blue-400" },
          { label: "Écart-type σ", val: stats.std, color: "text-violet-400" },
          { label: "Étendue (min–max)", val: `${stats.min} – ${stats.max}`, color: "text-slate-300" },
        ].map(s => (
          <div key={s.label} className="bg-slate-900 border border-slate-800 rounded-xl p-4 text-center">
            <p className={`text-lg font-bold ${s.color}`}>{s.val}</p>
            <p className="text-slate-500 text-xs mt-0.5">{s.label}</p>
          </div>
        ))}
      </div>

      {/* Main Chart */}
      <div className="bg-slate-900 border border-slate-800 rounded-xl p-5">
        <div className="flex items-start justify-between mb-5">
          <div>
            <h2 className="text-white font-semibold">
              {view === "scatter" ? "Nuage de points" : "Graphe de tendance"} — {topo}
            </h2>
            <p className="text-slate-400 mt-0.5" style={{ fontSize: "0.75rem" }}>
              {topoInfo.label} ({topoInfo.unite}) · {topoInfo.data.length} mesures · Limites : [{topoInfo.min}, {topoInfo.max}] {topoInfo.unite}
            </p>
          </div>
          <div className="flex items-center gap-3 text-xs">
            <div className="flex items-center gap-1.5"><div className="w-3 h-3 rounded-full bg-green-400" /><span className="text-slate-400">PASS ({passData.length})</span></div>
            <div className="flex items-center gap-1.5"><div className="w-3 h-3 rounded-full bg-red-400" /><span className="text-slate-400">FAIL ({failData.length})</span></div>
          </div>
        </div>

        {view === "scatter" ? (
          <ResponsiveContainer width="100%" height={380}>
            <ScatterChart margin={{ top: 10, right: 20, left: -10, bottom: 10 }}>
              <CartesianGrid strokeDasharray="3 3" stroke="#1e293b" />
              <XAxis
                type="number"
                dataKey="x"
                name="Mesure X"
                tick={{ fill: "#64748b", fontSize: 11 }}
                axisLine={false}
                tickLine={false}
                label={{ value: `Mesure X (${topoInfo.unite})`, position: "insideBottom", offset: -5, fill: "#64748b", fontSize: 11 }}
                domain={[topoInfo.min - (topoInfo.nominal * 0.15), topoInfo.max + (topoInfo.nominal * 0.15)]}
              />
              <YAxis
                type="number"
                dataKey="y"
                name="Mesure Y"
                tick={{ fill: "#64748b", fontSize: 11 }}
                axisLine={false}
                tickLine={false}
                label={{ value: `Mesure Y (${topoInfo.unite})`, angle: -90, position: "insideLeft", fill: "#64748b", fontSize: 11 }}
              />
              <Tooltip content={<CustomScatterTooltip />} />
              {/* Limit lines */}
              <ReferenceLine x={topoInfo.min} stroke="#f87171" strokeDasharray="5 5" strokeWidth={1.5} label={{ value: "Min", fill: "#f87171", fontSize: 10, position: "top" }} />
              <ReferenceLine x={topoInfo.max} stroke="#f87171" strokeDasharray="5 5" strokeWidth={1.5} label={{ value: "Max", fill: "#f87171", fontSize: 10, position: "top" }} />
              <ReferenceLine x={topoInfo.nominal} stroke="#64748b" strokeDasharray="3 3" strokeWidth={1} label={{ value: "Nominal", fill: "#64748b", fontSize: 10, position: "top" }} />
              <Scatter name="PASS" data={passData} fill="#22c55e" opacity={0.8} r={4} />
              <Scatter name="FAIL" data={failData} fill="#ef4444" opacity={0.9} r={5} />
            </ScatterChart>
          </ResponsiveContainer>
        ) : (
          <ResponsiveContainer width="100%" height={380}>
            <LineChart data={trendData} margin={{ top: 10, right: 20, left: -10, bottom: 10 }}>
              <CartesianGrid strokeDasharray="3 3" stroke="#1e293b" />
              <XAxis dataKey="test" tick={{ fill: "#64748b", fontSize: 11 }} axisLine={false} tickLine={false} label={{ value: "N° test", position: "insideBottom", offset: -5, fill: "#64748b", fontSize: 11 }} />
              <YAxis tick={{ fill: "#64748b", fontSize: 11 }} axisLine={false} tickLine={false} domain={[topoInfo.min - 5, topoInfo.max + 5]} />
              <Tooltip contentStyle={{ background: "#1e293b", border: "1px solid #334155", borderRadius: 8 }} itemStyle={{ color: "#e2e8f0", fontSize: 12 }} />
              <ReferenceLine y={topoInfo.min} stroke="#ef4444" strokeDasharray="5 5" strokeWidth={1.5} label={{ value: "Lim. inf", fill: "#ef4444", fontSize: 10 }} />
              <ReferenceLine y={topoInfo.max} stroke="#ef4444" strokeDasharray="5 5" strokeWidth={1.5} label={{ value: "Lim. sup", fill: "#ef4444", fontSize: 10 }} />
              <ReferenceLine y={topoInfo.nominal} stroke="#64748b" strokeDasharray="3 3" strokeWidth={1} />
              <Line type="monotone" dataKey="valeur" name={`${topoInfo.label} (${topoInfo.unite})`} stroke="#3b82f6" strokeWidth={2} dot={{ r: 3, fill: "#3b82f6" }} activeDot={{ r: 5 }} />
            </LineChart>
          </ResponsiveContainer>
        )}
      </div>

      {/* Comparison table */}
      <div className="bg-slate-900 border border-slate-800 rounded-xl p-5">
        <h2 className="text-white font-semibold mb-4">Comparaison par repère/topo</h2>
        <div className="overflow-x-auto">
          <table className="w-full">
            <thead>
              <tr className="border-b border-slate-800">
                {["Topo/Repère", "Composant", "Nb mesures", "PASS", "FAIL", "Taux PASS", "Moy.", "σ", "Statut"].map(h => (
                  <th key={h} className="text-left text-slate-400 px-3 py-2.5 whitespace-nowrap" style={{ fontSize: "0.75rem" }}>{h}</th>
                ))}
              </tr>
            </thead>
            <tbody className="divide-y divide-slate-800">
              {Object.entries(TOPO_DATA).map(([key, val]) => {
                const pass = val.data.filter(d => d.resultat === "PASS").length;
                const fail = val.data.length - pass;
                const rate = Math.round(pass / val.data.length * 100);
                const vals2 = val.data.map(d => d.x);
                const mean = (vals2.reduce((a, b) => a + b, 0) / vals2.length).toFixed(2);
                const std = Math.sqrt(vals2.map(v => (v - parseFloat(mean)) ** 2).reduce((a, b) => a + b, 0) / vals2.length).toFixed(3);
                return (
                  <tr key={key} className="hover:bg-slate-800/40 transition-colors">
                    <td className="px-3 py-3 text-blue-400 text-sm font-mono">{key}</td>
                    <td className="px-3 py-3 text-slate-300 text-sm">{val.label}</td>
                    <td className="px-3 py-3 text-slate-400 text-sm">{val.data.length}</td>
                    <td className="px-3 py-3 text-green-400 text-sm font-medium">{pass}</td>
                    <td className="px-3 py-3 text-red-400 text-sm font-medium">{fail}</td>
                    <td className="px-3 py-3">
                      <div className="flex items-center gap-2">
                        <div className="w-20 h-1.5 bg-slate-800 rounded-full overflow-hidden">
                          <div className={`h-full rounded-full ${rate >= 90 ? "bg-green-500" : rate >= 80 ? "bg-amber-500" : "bg-red-500"}`} style={{ width: `${rate}%` }} />
                        </div>
                        <span className={`text-sm font-medium ${rate >= 90 ? "text-green-400" : rate >= 80 ? "text-amber-400" : "text-red-400"}`}>{rate}%</span>
                      </div>
                    </td>
                    <td className="px-3 py-3 text-slate-400 text-sm">{mean} {val.unite}</td>
                    <td className="px-3 py-3 text-slate-400 text-sm">{std}</td>
                    <td className="px-3 py-3">
                      <span className={`text-xs px-2 py-0.5 rounded-full font-medium ${rate >= 90 ? "bg-green-500/10 text-green-400" : rate >= 80 ? "bg-amber-500/10 text-amber-400" : "bg-red-500/10 text-red-400"}`}>
                        {rate >= 90 ? "Conforme" : rate >= 80 ? "Attention" : "Critique"}
                      </span>
                    </td>
                  </tr>
                );
              })}
            </tbody>
          </table>
        </div>
      </div>
    </div>
  );
}
