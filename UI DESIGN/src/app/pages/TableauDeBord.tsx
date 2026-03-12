import { useEffect, useState } from "react";
import { Link } from "react-router";
import {
  FileText, AlertTriangle, CheckCircle, XCircle,
  FolderOpen, Activity, ArrowRight, Upload, Cpu
} from "lucide-react";
import { StatCard } from "../components/StatCard";
import {
  AreaChart, Area, BarChart, Bar,
  XAxis, YAxis, CartesianGrid, Tooltip, ResponsiveContainer
} from "recharts";
import { fetchSavedLogs, type SavedLogRecord } from "../lib/api";

const weeklyTests = [
  { jour: "Lun", pass: 142, fail: 18 },
  { jour: "Mar", pass: 158, fail: 12 },
  { jour: "Mer", pass: 134, fail: 24 },
  { jour: "Jeu", pass: 167, fail: 9 },
  { jour: "Ven", pass: 149, fail: 15 },
  { jour: "Sam", pass: 72, fail: 6 },
  { jour: "Dim", pass: 31, fail: 2 },
];

const failTrend = [
  { sem: "S1", taux: 8.2 }, { sem: "S2", taux: 7.4 }, { sem: "S3", taux: 9.1 },
  { sem: "S4", taux: 6.8 }, { sem: "S5", taux: 5.9 }, { sem: "S6", taux: 7.2 },
  { sem: "S7", taux: 6.1 }, { sem: "S8", taux: 5.3 },
];

const pendingDiag = [
  { ref: "PCB-2846", defaut: "Court-circuit R14", priorite: "Haute", testeur: "S. Amrani" },
  { ref: "PCB-2845", defaut: "Composant U7 manquant", priorite: "Critique", testeur: "K. Oussama" },
  { ref: "PCB-2831", defaut: "Tension hors spec VCC", priorite: "Moyenne", testeur: "H. Rachid" },
];

const CustomTooltip = ({ active, payload, label }: any) => {
  if (active && payload && payload.length) {
    return (
      <div className="bg-slate-800 border border-slate-700 rounded-lg px-3 py-2 text-xs">
        <p className="text-slate-300 mb-1 font-medium">{label}</p>
        {payload.map((p: any, i: number) => (
          <p key={i} style={{ color: p.color }}>{p.name}: {p.value}</p>
        ))}
      </div>
    );
  }
  return null;
};

const prioriteColor: Record<string, string> = {
  Critique: "bg-red-500/15 text-red-400 border border-red-500/30",
  Haute: "bg-orange-500/15 text-orange-400 border border-orange-500/30",
  Moyenne: "bg-amber-500/15 text-amber-400 border border-amber-500/30",
};

function formatDate(dateValue: string) {
  const date = new Date(dateValue);
  if (Number.isNaN(date.getTime())) return dateValue;

  return new Intl.DateTimeFormat("fr-FR", {
    day: "2-digit",
    month: "2-digit",
    year: "numeric",
    hour: "2-digit",
    minute: "2-digit"
  }).format(date);
}

function resultClasses(status: string | null) {
  switch ((status || "").toUpperCase()) {
    case "PASS":
      return "bg-green-500/10 text-green-400";
    case "FAIL":
      return "bg-red-500/10 text-red-400";
    case "ABORT":
      return "bg-amber-500/10 text-amber-400";
    default:
      return "bg-slate-500/10 text-slate-300";
  }
}

export function TableauDeBord() {
  const [recentLogs, setRecentLogs] = useState<SavedLogRecord[]>([]);

  useEffect(() => {
    fetchSavedLogs(5)
      .then((response) => setRecentLogs(response.logs))
      .catch(() => setRecentLogs([]));
  }, []);

  return (
    <div className="space-y-6 max-w-7xl mx-auto">
      <div className="grid grid-cols-2 lg:grid-cols-4 gap-4">
        <StatCard
          title="Tests aujourd'hui"
          value="389"
          sub="ICT + FCT combinés"
          icon={Activity}
          iconColor="text-blue-400"
          iconBg="bg-blue-500/10"
          trend={{ value: 8.4, positive: true }}
        />
        <StatCard
          title="Taux de PASS"
          value="92.1%"
          sub="Sur les 7 derniers jours"
          icon={CheckCircle}
          iconColor="text-green-400"
          iconBg="bg-green-500/10"
          trend={{ value: 1.2, positive: true }}
        />
        <StatCard
          title="Produits FAIL"
          value="34"
          sub="En attente de diagnostic"
          icon={XCircle}
          iconColor="text-red-400"
          iconBg="bg-red-500/10"
          badge={{ label: "3 critiques", color: "bg-red-500/10 text-red-400" }}
        />
        <StatCard
          title="Documents générés"
          value="127"
          sub="Ce mois-ci"
          icon={FolderOpen}
          iconColor="text-violet-400"
          iconBg="bg-violet-500/10"
          trend={{ value: 5.6, positive: true }}
        />
      </div>

      <div className="grid grid-cols-1 lg:grid-cols-3 gap-4">
        <div className="lg:col-span-2 bg-slate-900 border border-slate-800 rounded-xl p-5">
          <div className="flex items-center justify-between mb-4">
            <div>
              <h2 className="text-white font-semibold">Tests de la semaine</h2>
              <p className="text-slate-400" style={{ fontSize: "0.75rem" }}>PASS vs FAIL par jour</p>
            </div>
            <span className="text-xs bg-blue-500/10 text-blue-400 border border-blue-500/20 px-2.5 py-1 rounded-full">7 jours</span>
          </div>
          <ResponsiveContainer width="100%" height={220}>
            <BarChart data={weeklyTests} margin={{ top: 0, right: 0, left: -20, bottom: 0 }} barGap={3}>
              <CartesianGrid strokeDasharray="3 3" stroke="#1e293b" vertical={false} />
              <XAxis dataKey="jour" tick={{ fill: "#64748b", fontSize: 11 }} axisLine={false} tickLine={false} />
              <YAxis tick={{ fill: "#64748b", fontSize: 11 }} axisLine={false} tickLine={false} />
              <Tooltip content={<CustomTooltip />} />
              <Bar dataKey="pass" name="PASS" fill="#22c55e" radius={[4, 4, 0, 0]} />
              <Bar dataKey="fail" name="FAIL" fill="#ef4444" radius={[4, 4, 0, 0]} />
            </BarChart>
          </ResponsiveContainer>
        </div>

        <div className="bg-slate-900 border border-slate-800 rounded-xl p-5">
          <h2 className="text-white font-semibold mb-1">Evolution taux Fail</h2>
          <p className="text-slate-400 mb-4" style={{ fontSize: "0.75rem" }}>8 dernières semaines (%)</p>
          <ResponsiveContainer width="100%" height={220}>
            <AreaChart data={failTrend} margin={{ top: 0, right: 0, left: -25, bottom: 0 }}>
              <defs>
                <linearGradient id="failGrad" x1="0" y1="0" x2="0" y2="1">
                  <stop offset="5%" stopColor="#ef4444" stopOpacity={0.25} />
                  <stop offset="95%" stopColor="#ef4444" stopOpacity={0} />
                </linearGradient>
              </defs>
              <CartesianGrid strokeDasharray="3 3" stroke="#1e293b" />
              <XAxis dataKey="sem" tick={{ fill: "#64748b", fontSize: 11 }} axisLine={false} tickLine={false} />
              <YAxis tick={{ fill: "#64748b", fontSize: 11 }} axisLine={false} tickLine={false} />
              <Tooltip contentStyle={{ background: "#1e293b", border: "1px solid #334155", borderRadius: 8 }} itemStyle={{ color: "#f87171", fontSize: 12 }} />
              <Area type="monotone" dataKey="taux" name="Taux Fail %" stroke="#ef4444" strokeWidth={2} fill="url(#failGrad)" dot={{ r: 3, fill: "#ef4444" }} />
            </AreaChart>
          </ResponsiveContainer>
        </div>
      </div>

      <div className="grid grid-cols-1 lg:grid-cols-2 gap-4">
        <div className="bg-slate-900 border border-slate-800 rounded-xl p-5">
          <div className="flex items-center justify-between mb-4">
            <h2 className="text-white font-semibold">Derniers logs importés</h2>
            <Link to="/logs" className="flex items-center gap-1 text-blue-400 hover:text-blue-300 transition-colors" style={{ fontSize: "0.75rem" }}>
              Voir tout <ArrowRight className="w-3 h-3" />
            </Link>
          </div>
          <div className="space-y-2">
            {recentLogs.length === 0 && (
              <div className="py-6 text-slate-500 text-sm">Aucun log enregistré pour le moment.</div>
            )}
            {recentLogs.map((log) => (
              <div key={log.id} className="flex items-center justify-between py-2 border-b border-slate-800 last:border-0">
                <div className="flex items-center gap-3">
                  <div className="w-8 h-8 rounded-lg bg-slate-800 flex items-center justify-center flex-shrink-0">
                    <Cpu className="w-4 h-4 text-slate-400" />
                  </div>
                  <div>
                    <p className="text-slate-200 text-sm font-medium">{log.logCode}</p>
                    <p className="text-slate-500" style={{ fontSize: "0.72rem" }}>{log.tester || "—"} · {log.testType}</p>
                  </div>
                </div>
                <div className="text-right">
                  <span className={`text-xs font-bold px-2 py-0.5 rounded ${resultClasses(log.status)}`}>
                    {(log.status || "UNKNOWN").toUpperCase()}
                  </span>
                  <p className="text-slate-600 mt-1" style={{ fontSize: "0.65rem" }}>{formatDate(log.dateCreation)}</p>
                </div>
              </div>
            ))}
          </div>
        </div>

        <div className="bg-slate-900 border border-slate-800 rounded-xl p-5">
          <div className="flex items-center justify-between mb-4">
            <h2 className="text-white font-semibold">Diagnostics en attente</h2>
            <Link to="/diagnostic" className="flex items-center gap-1 text-blue-400 hover:text-blue-300 transition-colors" style={{ fontSize: "0.75rem" }}>
              Ouvrir <ArrowRight className="w-3 h-3" />
            </Link>
          </div>
          <div className="space-y-3">
            {pendingDiag.map((d) => (
              <div key={d.ref} className="p-3 bg-slate-800/60 rounded-lg border border-slate-700/50 flex items-start justify-between gap-3">
                <div className="flex items-start gap-3">
                  <AlertTriangle className="w-4 h-4 text-orange-400 mt-0.5 flex-shrink-0" />
                  <div>
                    <div className="flex items-center gap-2">
                      <span className="text-slate-200 text-sm font-medium">{d.ref}</span>
                      <span className={`text-xs px-2 py-0.5 rounded-full font-medium ${prioriteColor[d.priorite]}`}>{d.priorite}</span>
                    </div>
                    <p className="text-slate-400 mt-0.5" style={{ fontSize: "0.75rem" }}>{d.defaut}</p>
                    <p className="text-slate-600" style={{ fontSize: "0.68rem" }}>Testeur: {d.testeur}</p>
                  </div>
                </div>
                <Link to="/diagnostic" className="flex-shrink-0 px-2.5 py-1 bg-blue-600/20 text-blue-400 rounded-lg hover:bg-blue-600/30 transition-colors" style={{ fontSize: "0.72rem" }}>
                  Analyser
                </Link>
              </div>
            ))}
          </div>

          <div className="mt-4 pt-4 border-t border-slate-800 grid grid-cols-2 gap-2">
            <Link to="/logs" className="flex items-center justify-center gap-2 p-2.5 bg-blue-600/10 border border-blue-500/20 rounded-lg text-blue-400 hover:bg-blue-600/20 transition-colors text-xs font-medium">
              <Upload className="w-3.5 h-3.5" /> Importer logs
            </Link>
            <Link to="/documents" className="flex items-center justify-center gap-2 p-2.5 bg-violet-600/10 border border-violet-500/20 rounded-lg text-violet-400 hover:bg-violet-600/20 transition-colors text-xs font-medium">
              <FileText className="w-3.5 h-3.5" /> Générer doc
            </Link>
          </div>
        </div>
      </div>
    </div>
  );
}
