import { useEffect, useMemo, useRef, useState } from "react";
import {
  Upload,
  Search,
  Download,
  CheckCircle,
  XCircle,
  ChevronDown,
  FileSpreadsheet,
  Eye,
  RefreshCw,
  AlertCircle,
  LoaderCircle
} from "lucide-react";
import { toast } from "sonner";

import {
  fetchSavedLogDetail,
  fetchSavedLogs,
  type SavedLogDetail,
  type SavedLogRecord,
  uploadLogsToDatabase
} from "../lib/api";

const TYPES = ["Tous", "ICT", "FCT"];
const RESULTS = ["Tous", "PASS", "FAIL", "ABORT"];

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

function resultBadgeClasses(status: string | null) {
  switch (String(status || "").toUpperCase()) {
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

function ResultIcon({ status }: { status: string | null }) {
  return String(status || "").toUpperCase() === "PASS"
    ? <CheckCircle className="w-3.5 h-3.5" />
    : <XCircle className="w-3.5 h-3.5" />;
}

export function LogsICTFCT() {
  const fileInputRef = useRef<HTMLInputElement | null>(null);
  const [logs, setLogs] = useState<SavedLogRecord[]>([]);
  const [totalLogs, setTotalLogs] = useState(0);
  const [loading, setLoading] = useState(true);
  const [refreshing, setRefreshing] = useState(false);
  const [uploading, setUploading] = useState(false);
  const [error, setError] = useState("");
  const [search, setSearch] = useState("");
  const [type, setType] = useState("Tous");
  const [result, setResult] = useState("Tous");
  const [showImport, setShowImport] = useState(false);
  const [dragging, setDragging] = useState(false);
  const [selectedLogId, setSelectedLogId] = useState<number | null>(null);
  const [selectedLogDetail, setSelectedLogDetail] = useState<SavedLogDetail | null>(null);
  const [detailLoading, setDetailLoading] = useState(false);

  async function loadLogs(showLoader = false) {
    if (showLoader) setLoading(true);
    setRefreshing(true);
    setError("");

    try {
      const response = await fetchSavedLogs();
      setLogs(response.logs);
      setTotalLogs(response.totalLogs);
      if (!response.logs.some((log) => log.id === selectedLogId)) {
        setSelectedLogId(response.logs[0]?.id ?? null);
      }
    } catch (loadError) {
      setError(loadError instanceof Error ? loadError.message : "Impossible de charger les logs");
    } finally {
      setLoading(false);
      setRefreshing(false);
    }
  }

  useEffect(() => {
    void loadLogs(true);
  }, []);

  useEffect(() => {
    if (!selectedLogId) {
      setSelectedLogDetail(null);
      return;
    }

    let active = true;
    setDetailLoading(true);

    fetchSavedLogDetail(selectedLogId)
      .then((detail) => {
        if (!active) return;
        setSelectedLogDetail(detail);
      })
      .catch(() => {
        if (!active) return;
        setSelectedLogDetail(null);
      })
      .finally(() => {
        if (!active) return;
        setDetailLoading(false);
      });

    return () => {
      active = false;
    };
  }, [selectedLogId]);

  async function handleFiles(files: File[]) {
    if (!files.length) return;

    setUploading(true);
    setError("");
    const loadingToastId = toast.loading("Import en cours", {
      description: "Les fichiers sont en train d'etre enregistres dans la base de donnees.",
      duration: Infinity,
    });

    try {
      const response = await uploadLogsToDatabase(files);
      const descriptionParts = [`${response.insertedCount} ajoutes en base`];
      if (response.skippedCount > 0) {
        descriptionParts.push(`${response.skippedCount} ignores`);
      }

      toast.success("Import termine", {
        id: loadingToastId,
        description: descriptionParts.join(" • "),
      });

      await loadLogs(false);
      setShowImport(false);
    } catch (uploadError) {
      const message = uploadError instanceof Error ? uploadError.message : "Impossible d'ajouter les logs";
      setError(message);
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

  const filteredLogs = useMemo(() => (
    logs.filter((log) => {
      const matchesSearch = !search || [
        log.fileName,
        log.logCode,
        log.sn || "",
        log.family || "",
        log.programName || ""
      ].some((value) => value.toLowerCase().includes(search.toLowerCase()));

      if (!matchesSearch) return false;
      if (type !== "Tous" && log.testType !== type) return false;
      if (result !== "Tous" && (log.status || "UNKNOWN").toUpperCase() !== result) return false;
      return true;
    })
  ), [logs, result, search, type]);

  const selectedSummary = filteredLogs.find((log) => log.id === selectedLogId) || null;

  return (
    <div className="space-y-5 max-w-7xl mx-auto">
      <div className="flex items-center justify-between gap-4 flex-wrap">
        <div className="flex items-center gap-3 flex-wrap">
          <div className="relative">
            <Search className="absolute left-3 top-1/2 -translate-y-1/2 w-3.5 h-3.5 text-slate-400" />
            <input
              value={search}
              onChange={(e) => setSearch(e.target.value)}
              placeholder="Rechercher par code, SN ou fichier..."
              className="bg-slate-900 border border-slate-700 rounded-lg pl-9 pr-4 py-2 text-sm text-slate-200 placeholder-slate-500 focus:outline-none focus:border-blue-500 w-72"
            />
          </div>
          {[
            { label: "Type", options: TYPES, value: type, setter: setType },
            { label: "Resultat", options: RESULTS, value: result, setter: setResult },
          ].map((filter) => (
            <div key={filter.label} className="relative">
              <select
                value={filter.value}
                onChange={(e) => filter.setter(e.target.value)}
                className="appearance-none bg-slate-900 border border-slate-700 rounded-lg px-3 pr-8 py-2 text-sm text-slate-300 focus:outline-none focus:border-blue-500 cursor-pointer"
              >
                {filter.options.map((option) => <option key={option}>{option}</option>)}
              </select>
              <ChevronDown className="absolute right-2 top-1/2 -translate-y-1/2 w-3.5 h-3.5 text-slate-400 pointer-events-none" />
            </div>
          ))}
          <button
            onClick={() => void loadLogs(false)}
            className="flex items-center gap-2 px-3 py-2 bg-slate-800 hover:bg-slate-700 border border-slate-700 rounded-lg text-slate-300 text-sm transition-colors"
            disabled={refreshing || uploading}
          >
            <RefreshCw className={`w-4 h-4 ${refreshing ? "animate-spin" : ""}`} />
            Recharger
          </button>
        </div>

        <div className="flex items-center gap-2 flex-wrap">
          <div className="flex items-center gap-2 px-3 py-2 bg-emerald-500/10 border border-emerald-500/20 rounded-lg text-emerald-300 text-sm">
            <span className="inline-flex h-2 w-2 rounded-full bg-emerald-400" />
            <span>{totalLogs} logs en base</span>
          </div>
          <button className="flex items-center gap-2 px-3 py-2 bg-slate-800 border border-slate-700 rounded-lg text-slate-500 text-sm cursor-not-allowed">
            <Download className="w-4 h-4" />
            Exporter
          </button>
          <button
            onClick={() => setShowImport((current) => !current)}
            disabled={uploading}
            className="flex items-center gap-2 px-4 py-2 bg-blue-600 hover:bg-blue-500 disabled:opacity-60 disabled:cursor-not-allowed rounded-lg text-white text-sm transition-colors font-medium"
          >
            {uploading ? <LoaderCircle className="w-4 h-4 animate-spin" /> : <Upload className="w-4 h-4" />}
            {uploading ? "Import en cours..." : "Ajouter des logs"}
          </button>
        </div>
      </div>

      {uploading && (
        <div className="rounded-xl border border-blue-500/30 bg-blue-500/10 px-4 py-4">
          <div className="flex items-center gap-3 text-blue-200">
            <LoaderCircle className="w-5 h-5 animate-spin" />
            <div>
              <p className="text-sm font-medium">Import vers la base de donnees en cours</p>
              <p className="text-xs text-blue-200/80">
                L'application attend la fin de l'enregistrement. N'interrompez pas cette operation.
              </p>
            </div>
          </div>
        </div>
      )}

      <input
        ref={fileInputRef}
        type="file"
        multiple
        accept=".log,.txt,.csv"
        className="hidden"
        onChange={(e) => void handleFiles(Array.from(e.target.files || []))}
      />

      {error && (
        <div className="rounded-xl border px-4 py-3 text-sm border-red-500/30 bg-red-500/10 text-red-300">
          <span className="flex items-center gap-2">
            <AlertCircle className="w-4 h-4" />
            {error}
          </span>
        </div>
      )}

      {showImport && (
        <div
          onDragOver={(e) => {
            e.preventDefault();
            setDragging(true);
          }}
          onDragLeave={() => setDragging(false)}
          onDrop={(e) => {
            e.preventDefault();
            setDragging(false);
            void handleFiles(Array.from(e.dataTransfer.files || []));
          }}
          className={`border-2 border-dashed rounded-xl p-8 text-center transition-all ${dragging ? "border-blue-400 bg-blue-500/5" : "border-slate-700 bg-slate-900/50"}`}
        >
          <FileSpreadsheet className="w-10 h-10 text-slate-500 mx-auto mb-3" />
          <p className="text-slate-300 font-medium">
            {uploading ? "Ajout en base de donnees..." : "Deposer les fichiers ici pour les enregistrer directement"}
          </p>
          <p className="text-slate-500 text-sm mt-1">
            Les fichiers sont envoyes vers la base et seront recharges automatiquement au prochain lancement.
          </p>
          <button
            onClick={() => fileInputRef.current?.click()}
            disabled={uploading}
            className="mt-4 px-4 py-2 bg-blue-600 hover:bg-blue-500 disabled:opacity-60 text-white rounded-lg text-sm transition-colors font-medium"
          >
            {uploading ? "Import en cours..." : "Parcourir les fichiers"}
          </button>
        </div>
      )}

      <div className="grid grid-cols-2 sm:grid-cols-4 gap-3">
        {[
          { label: "Total en base", value: totalLogs, color: "text-slate-200" },
          { label: "PASS", value: logs.filter((log) => (log.status || "").toUpperCase() === "PASS").length, color: "text-green-400" },
          { label: "FAIL", value: logs.filter((log) => (log.status || "").toUpperCase() === "FAIL").length, color: "text-red-400" },
          { label: "ABORT", value: logs.filter((log) => (log.status || "").toUpperCase() === "ABORT").length, color: "text-amber-400" },
        ].map((stat) => (
          <div key={stat.label} className="bg-slate-900 border border-slate-800 rounded-lg p-3 text-center">
            <p className={`text-xl font-bold ${stat.color}`}>{stat.value}</p>
            <p className="text-slate-500 text-xs mt-0.5">{stat.label}</p>
          </div>
        ))}
      </div>

      <div className="flex gap-4">
        <div className={`flex-1 bg-slate-900 border border-slate-800 rounded-xl overflow-hidden ${selectedSummary ? "min-w-0" : ""}`}>
          <div className="overflow-x-auto">
            <table className="w-full">
              <thead>
                <tr className="border-b border-slate-800 bg-slate-800/50">
                  {["Code", "Fichier", "Date test", "Type", "Resultat", "Mesures", "SN", ""].map((heading) => (
                    <th key={heading} className="text-left text-slate-400 px-4 py-3 whitespace-nowrap text-xs">{heading}</th>
                  ))}
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-800">
                {!loading && filteredLogs.map((log) => (
                  <tr
                    key={log.id}
                    className={`hover:bg-slate-800/50 transition-colors cursor-pointer ${selectedLogId === log.id ? "bg-blue-600/10 border-l-2 border-blue-500" : ""}`}
                    onClick={() => setSelectedLogId(selectedLogId === log.id ? null : log.id)}
                  >
                    <td className="px-4 py-3 text-blue-400 text-xs font-mono">{log.logCode}</td>
                    <td className="px-4 py-3 text-slate-200 text-sm font-medium">{log.fileName}</td>
                    <td className="px-4 py-3 text-slate-400 text-sm whitespace-nowrap">{formatDate(log.dateCreation)}</td>
                    <td className="px-4 py-3 text-slate-300 text-sm">{log.testType}</td>
                    <td className="px-4 py-3">
                      <span className={`flex items-center gap-1.5 text-xs font-bold w-fit ${resultBadgeClasses(log.status)}`}>
                        <ResultIcon status={log.status} />
                        {(log.status || "UNKNOWN").toUpperCase()}
                      </span>
                    </td>
                    <td className="px-4 py-3 text-slate-400 text-sm">{log.measurementCount}</td>
                    <td className="px-4 py-3 text-slate-500 text-xs">{log.sn || "-"}</td>
                    <td className="px-4 py-3">
                      <button className="p-1 rounded text-slate-500 hover:text-blue-400 transition-colors">
                        <Eye className="w-4 h-4" />
                      </button>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
            {loading && (
              <div className="text-center py-12 text-slate-500">Chargement des logs enregistres...</div>
            )}
            {!loading && filteredLogs.length === 0 && (
              <div className="text-center py-12 text-slate-500">Aucun log enregistre ne correspond aux filtres selectionnes.</div>
            )}
          </div>
          <div className="px-4 py-3 border-t border-slate-800 flex items-center justify-between">
            <p className="text-slate-500 text-xs">{filteredLogs.length} logs affiches</p>
            <p className="text-slate-600 text-xs">Charges automatiquement depuis la base</p>
          </div>
        </div>

        {selectedSummary && (
          <div className="w-[26rem] bg-slate-900 border border-slate-800 rounded-xl p-5 flex-shrink-0 self-start">
            <div className="flex items-center justify-between mb-4">
              <h3 className="text-white font-semibold text-sm">Detail du log</h3>
              <button onClick={() => setSelectedLogId(null)} className="text-slate-500 hover:text-slate-300 text-xs">x</button>
            </div>
            {detailLoading && (
              <div className="text-slate-500 text-sm mb-4">Chargement du contenu enregistre...</div>
            )}
            <div className="space-y-3">
              {[
                { label: "Code complet", value: selectedLogDetail?.logCode || selectedSummary.logCode },
                { label: "Fichier", value: selectedLogDetail?.fileName || selectedSummary.fileName },
                { label: "Date test", value: formatDate(selectedLogDetail?.dateCreation || selectedSummary.dateCreation) },
                { label: "Type", value: selectedLogDetail?.testType || selectedSummary.testType },
                { label: "Resultat", value: (selectedLogDetail?.status || selectedSummary.status || "UNKNOWN").toUpperCase() },
                { label: "Famille", value: selectedLogDetail?.family || selectedSummary.family || "-" },
                { label: "SN", value: selectedLogDetail?.sn || selectedSummary.sn || "-" },
                { label: "Programme", value: selectedLogDetail?.programName || selectedSummary.programName || "-" },
                { label: "Mode", value: selectedLogDetail?.mode || selectedSummary.mode || "-" },
                { label: "Mesures utiles", value: String(selectedLogDetail?.parsedMeasurements.length ?? selectedSummary.measurementCount) },
              ].map((item) => (
                <div key={item.label} className="flex justify-between items-center border-b border-slate-800 pb-2 gap-3">
                  <span className="text-slate-500 text-xs">{item.label}</span>
                  <span className="text-slate-200 text-xs font-medium text-right break-all">{item.value}</span>
                </div>
              ))}
            </div>

            <div className="mt-5">
              <h4 className="text-slate-300 text-xs font-semibold uppercase tracking-wide mb-2">Contenu brut enregistre</h4>
              <div className="max-h-56 overflow-auto rounded-lg border border-slate-800 bg-slate-950/70 p-3">
                <pre className="text-[11px] leading-5 text-slate-300 whitespace-pre-wrap break-words">
                  {selectedLogDetail?.rawContent || "Aucun contenu brut disponible."}
                </pre>
              </div>
            </div>

            <div className="mt-5">
              <h4 className="text-slate-300 text-xs font-semibold uppercase tracking-wide mb-2">Mesures enregistrees</h4>
              <div className="max-h-64 overflow-auto rounded-lg border border-slate-800 bg-slate-950/50">
                <table className="w-full">
                  <thead>
                    <tr className="border-b border-slate-800 bg-slate-900/70">
                      {["Code", "Valeur", "Min", "Max"].map((heading) => (
                        <th key={heading} className="px-3 py-2 text-left text-[11px] text-slate-500">{heading}</th>
                      ))}
                    </tr>
                  </thead>
                  <tbody className="divide-y divide-slate-800">
                    {(selectedLogDetail?.parsedMeasurements || []).map((measurement, index) => (
                      <tr key={`${measurement.code}-${measurement.lineNumber || index}`}>
                        <td className="px-3 py-2 text-[11px] text-blue-300 font-mono">{measurement.code}</td>
                        <td className="px-3 py-2 text-[11px] text-slate-300">{measurement.actualDisplay || "-"}</td>
                        <td className="px-3 py-2 text-[11px] text-slate-400">{measurement.minDisplay}</td>
                        <td className="px-3 py-2 text-[11px] text-slate-400">{measurement.maxDisplay}</td>
                      </tr>
                    ))}
                    {!detailLoading && (selectedLogDetail?.parsedMeasurements.length || 0) === 0 && (
                      <tr>
                        <td colSpan={4} className="px-3 py-4 text-center text-[11px] text-slate-500">
                          Aucune mesure enregistree pour ce fichier.
                        </td>
                      </tr>
                    )}
                  </tbody>
                </table>
              </div>
            </div>
          </div>
        )}
      </div>

      <div className="flex items-center justify-between rounded-xl border border-slate-800 bg-slate-900/70 px-4 py-3">
        <p className="text-slate-400 text-sm">
          Base de donnees TestLog synchronisee avec les imports de cette application.
        </p>
        <p className="text-emerald-300 text-sm font-medium">{totalLogs} fichiers importes depuis la base</p>
      </div>
    </div>
  );
}
