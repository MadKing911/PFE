import { useState, useRef, useEffect } from "react";
import {
  AlertTriangle, CheckCircle, XCircle, Bot, Send,
  ChevronRight, Cpu, RotateCcw, FileText, Zap, Clock
} from "lucide-react";

const FAIL_PRODUCTS = [
  { ref: "PCB-2846", topo: "TOPO-B07", testeur: "S. Amrani", date: "28/12/2025 14:18", type: "FCT", defauts: ["Court-circuit entre R14 et GND", "Tension de sortie hors spec (4.2V vs 5.0V)"], priorite: "Haute" },
  { ref: "PCB-2845", topo: "TOPO-A12", testeur: "K. Oussama", date: "28/12/2025 13:55", type: "ICT", defauts: ["Composant U7 absent ou mal soudé"], priorite: "Critique" },
  { ref: "PCB-2841", topo: "TOPO-A12", testeur: "K. Oussama", date: "27/12/2025 15:48", type: "ICT", defauts: ["R22 valeur hors tolérance (142Ω vs 100Ω)", "C8 court-circuit", "Signal CLK absent"], priorite: "Critique" },
  { ref: "PCB-2838", topo: "TOPO-D01", testeur: "S. Amrani", date: "27/12/2025 14:55", type: "FCT", defauts: ["Courant de veille excessif (45mA vs 20mA max)"], priorite: "Haute" },
  { ref: "PCB-2836", topo: "TOPO-C03", testeur: "K. Oussama", date: "26/12/2025 10:45", type: "ICT", defauts: ["D3 polarité inversée", "Résistance pull-up absente"], priorite: "Moyenne" },
];

const AI_RESPONSES: Record<string, string[]> = {
  "PCB-2846": [
    "🔍 **Analyse initiale — PCB-2846 (TOPO-B07)**\n\nLe log indique deux défauts : un court-circuit R14/GND et une tension de sortie de 4.2V (spécification : 5.0V ± 3%).\n\n**Hypothèse principale :** Le court-circuit sur R14 est probablement la cause racine — il crée une chute de tension anormale sur le rail d'alimentation.\n\n**Étapes recommandées :**\n1. Inspecter visuellement R14 et ses pads sous binoculaire\n2. Mesurer la résistance entre R14 et GND (doit être > 1kΩ)\n3. Vérifier la soudure (pont de soudure probable)\n4. Si court-circuit confirmé → retouche ou remplacement R14",
    "✅ **Confirmation du défaut**\n\nSi la mesure résistance R14-GND < 10Ω, le court-circuit est confirmé. Procéder à :\n- Nettoyage du pont de soudure à la pompe à dessouder\n- Re-test ICT après retouche\n- Documenter la correction dans le rapport de non-conformité\n\n**Classification :** Défaut de procédé soudure (DPS-003)",
  ],
  "PCB-2845": [
    "🔍 **Analyse initiale — PCB-2845 (TOPO-A12)**\n\nDéfaut signalé : composant U7 absent ou mal soudé.\n\n**Hypothèse principale :** Le test ICT détecte l'absence de signal sur les broches de U7. Deux causes possibles :\n1. Composant omis lors du placement automatique (erreur pick-and-place)\n2. Soudure défectueuse (composant mal positionné/tombe lors du reflow)\n\n**Étapes recommandées :**\n1. Inspection visuelle de l'emplacement U7 sous binoculaire\n2. Vérifier avec le programme de vision automatique si disponible\n3. Tester la continuité des broches 1-8 de U7",
    "🛠️ **Plan d'action**\n\nSi U7 est physiquement absent → insertion manuelle et re-brasage\nSi U7 est présent mais mal soudé → retouche soudure manuelle\n\n**Après correction :**\n- Re-tester en ICT complet\n- Vérifier les autres cartes du même lot (risque systémique)\n- Signaler à la production pour vérification du programme placement\n\n**Classification :** Défaut placement composant (DPC-007)",
  ],
  default: [
    "🔍 **Analyse en cours...**\n\nJ'analyse les données du log de test. Voici les étapes initiales recommandées :\n\n1. Vérification visuelle de la carte sous binoculaire\n2. Mesure des tensions d'alimentation aux points de test\n3. Contrôle des composants identifiés en défaut\n\n**Que souhaitez-vous vérifier en premier ?**",
    "📋 **Rapport préliminaire disponible**\n\nBased sur les défauts détectés, je recommande une inspection approfondie des zones concernées. Voulez-vous que je génère un rapport de diagnostic complet ?",
  ]
};

type Message = { role: "user" | "ai"; text: string; time: string };

const prioriteColor: Record<string, string> = {
  Critique: "border-l-red-500 bg-red-500/5",
  Haute: "border-l-orange-500 bg-orange-500/5",
  Moyenne: "border-l-amber-500 bg-amber-500/5",
};
const prioriteBadge: Record<string, string> = {
  Critique: "bg-red-500/15 text-red-400 border border-red-500/30",
  Haute: "bg-orange-500/15 text-orange-400 border border-orange-500/30",
  Moyenne: "bg-amber-500/15 text-amber-400 border border-amber-500/30",
};

function formatMsg(text: string) {
  return text.split('\n').map((line, i) => {
    if (line.startsWith('**') && line.endsWith('**')) {
      return <p key={i} className="font-semibold text-slate-100 mt-2 first:mt-0">{line.replace(/\*\*/g, '')}</p>;
    }
    if (line.match(/^\*\*.*\*\*/)) {
      return <p key={i} className="mt-1">{line.replace(/\*\*(.*?)\*\*/g, (_: string, m: string) => m)}</p>;
    }
    if (line.match(/^\d\./)) {
      return <p key={i} className="ml-4 text-slate-300">{line}</p>;
    }
    if (line.startsWith('-')) {
      return <p key={i} className="ml-4 text-slate-300">{line}</p>;
    }
    return <p key={i} className={line === '' ? 'mt-1' : ''}>{line}</p>;
  });
}

export function DiagnosticFail() {
  const [selected, setSelected] = useState<string | null>(null);
  const [messages, setMessages] = useState<Message[]>([]);
  const [input, setInput] = useState("");
  const [aiStep, setAiStep] = useState(0);
  const [confirmedDefects, setConfirmedDefects] = useState<Set<string>>(new Set());
  const [isTyping, setIsTyping] = useState(false);
  const bottomRef = useRef<HTMLDivElement>(null);

  const product = FAIL_PRODUCTS.find(p => p.ref === selected);

  useEffect(() => {
    bottomRef.current?.scrollIntoView({ behavior: "smooth" });
  }, [messages, isTyping]);

  const startDiagnostic = (ref: string) => {
    setSelected(ref);
    setAiStep(0);
    const responses = AI_RESPONSES[ref] ?? AI_RESPONSES.default;
    setIsTyping(true);
    setTimeout(() => {
      setIsTyping(false);
      setMessages([{ role: "ai", text: responses[0], time: new Date().toLocaleTimeString("fr-FR", { hour: "2-digit", minute: "2-digit" }) }]);
    }, 1200);
  };

  const sendMessage = () => {
    if (!input.trim() || !selected) return;
    const userMsg: Message = { role: "user", text: input, time: new Date().toLocaleTimeString("fr-FR", { hour: "2-digit", minute: "2-digit" }) };
    setMessages(prev => [...prev, userMsg]);
    setInput("");
    setIsTyping(true);
    const responses = AI_RESPONSES[selected] ?? AI_RESPONSES.default;
    const nextStep = Math.min(aiStep + 1, responses.length - 1);
    setTimeout(() => {
      setIsTyping(false);
      setAiStep(nextStep);
      setMessages(prev => [...prev, { role: "ai", text: responses[nextStep], time: new Date().toLocaleTimeString("fr-FR", { hour: "2-digit", minute: "2-digit" }) }]);
    }, 1500 + Math.random() * 500);
  };

  const toggleDefect = (key: string) => {
    setConfirmedDefects(prev => {
      const next = new Set(prev);
      next.has(key) ? next.delete(key) : next.add(key);
      return next;
    });
  };

  return (
    <div className="max-w-7xl mx-auto h-full">
      <div className="flex gap-4 h-full" style={{ minHeight: "calc(100vh - 140px)" }}>
        {/* Product list */}
        <div className="w-80 flex-shrink-0 flex flex-col gap-3">
          <div className="bg-slate-900 border border-slate-800 rounded-xl p-4">
            <div className="flex items-center gap-2 mb-3">
              <AlertTriangle className="w-4 h-4 text-red-400" />
              <h2 className="text-white font-semibold text-sm">Produits Fail</h2>
              <span className="ml-auto bg-red-500/15 text-red-400 text-xs px-2 py-0.5 rounded-full font-medium">{FAIL_PRODUCTS.length}</span>
            </div>
            <div className="space-y-2">
              {FAIL_PRODUCTS.map(p => (
                <button
                  key={p.ref}
                  onClick={() => startDiagnostic(p.ref)}
                  className={`w-full text-left p-3 rounded-xl border-l-4 transition-all ${prioriteColor[p.priorite]} ${selected === p.ref ? "ring-1 ring-blue-500" : "border border-slate-800 hover:border-slate-700"}`}
                >
                  <div className="flex items-center justify-between mb-1">
                    <span className="text-slate-200 text-sm font-semibold">{p.ref}</span>
                    <span className={`text-xs px-1.5 py-0.5 rounded-full font-medium ${prioriteBadge[p.priorite]}`}>{p.priorite}</span>
                  </div>
                  <p className="text-slate-500 text-xs">{p.topo} · {p.type}</p>
                  <p className="text-slate-600 text-xs mt-0.5">{p.defauts.length} défaut(s)</p>
                  <div className="flex items-center justify-between mt-2">
                    <span className="text-slate-600 text-xs">{p.testeur}</span>
                    {selected === p.ref
                      ? <span className="text-blue-400 text-xs flex items-center gap-1"><Zap className="w-3 h-3" />En cours</span>
                      : <ChevronRight className="w-3.5 h-3.5 text-slate-600" />
                    }
                  </div>
                </button>
              ))}
            </div>
          </div>
        </div>

        {/* Main diagnostic area */}
        <div className="flex-1 flex flex-col gap-4 min-w-0">
          {!selected ? (
            <div className="flex-1 flex items-center justify-center bg-slate-900 border border-slate-800 rounded-xl">
              <div className="text-center">
                <Bot className="w-14 h-14 text-slate-700 mx-auto mb-4" />
                <p className="text-slate-400 font-medium">Sélectionnez un produit Fail</p>
                <p className="text-slate-600 text-sm mt-1">Le moteur de diagnostic IA s'activera automatiquement</p>
              </div>
            </div>
          ) : product && (
            <>
              {/* Product info bar */}
              <div className="bg-slate-900 border border-slate-800 rounded-xl p-4">
                <div className="flex items-center justify-between flex-wrap gap-3">
                  <div className="flex items-center gap-3">
                    <div className="w-10 h-10 bg-red-500/10 rounded-xl flex items-center justify-center">
                      <Cpu className="w-5 h-5 text-red-400" />
                    </div>
                    <div>
                      <div className="flex items-center gap-2">
                        <span className="text-white font-semibold">{product.ref}</span>
                        <span className={`text-xs px-2 py-0.5 rounded-full font-medium ${prioriteBadge[product.priorite]}`}>{product.priorite}</span>
                        <span className="text-xs px-2 py-0.5 rounded bg-slate-800 text-slate-300">{product.type}</span>
                      </div>
                      <p className="text-slate-500 text-xs">{product.topo} · {product.testeur} · {product.date}</p>
                    </div>
                  </div>
                  <div className="flex items-center gap-2">
                    <button
                      onClick={() => { setSelected(null); setMessages([]); setConfirmedDefects(new Set()); setAiStep(0); }}
                      className="flex items-center gap-1.5 px-3 py-1.5 bg-slate-800 border border-slate-700 rounded-lg text-slate-400 text-xs hover:bg-slate-700 transition-colors"
                    >
                      <RotateCcw className="w-3.5 h-3.5" /> Réinitialiser
                    </button>
                    <button className="flex items-center gap-1.5 px-3 py-1.5 bg-blue-600/20 border border-blue-500/30 rounded-lg text-blue-400 text-xs hover:bg-blue-600/30 transition-colors">
                      <FileText className="w-3.5 h-3.5" /> Générer rapport
                    </button>
                  </div>
                </div>

                {/* Defect checklist */}
                <div className="mt-3 pt-3 border-t border-slate-800">
                  <p className="text-slate-400 text-xs mb-2 font-medium">Défauts détectés — validation technicien :</p>
                  <div className="flex flex-wrap gap-2">
                    {product.defauts.map((d, i) => {
                      const key = `${product.ref}-${i}`;
                      const confirmed = confirmedDefects.has(key);
                      return (
                        <button
                          key={i}
                          onClick={() => toggleDefect(key)}
                          className={`flex items-center gap-2 px-3 py-1.5 rounded-lg border text-xs transition-all ${confirmed ? "bg-green-500/10 border-green-500/30 text-green-400" : "bg-slate-800 border-slate-700 text-slate-400 hover:border-slate-600"}`}
                        >
                          {confirmed ? <CheckCircle className="w-3.5 h-3.5" /> : <XCircle className="w-3.5 h-3.5 text-slate-600" />}
                          {d}
                        </button>
                      );
                    })}
                  </div>
                  {confirmedDefects.size > 0 && (
                    <p className="text-green-400 text-xs mt-2">✓ {confirmedDefects.size} défaut(s) confirmé(s) par le technicien</p>
                  )}
                </div>
              </div>

              {/* Chat */}
              <div className="flex-1 bg-slate-900 border border-slate-800 rounded-xl flex flex-col overflow-hidden">
                <div className="px-4 py-3 border-b border-slate-800 flex items-center gap-2">
                  <div className="w-2 h-2 rounded-full bg-green-400 animate-pulse" />
                  <Bot className="w-4 h-4 text-blue-400" />
                  <span className="text-slate-300 text-sm font-medium">Moteur Diagnostic IA</span>
                  <span className="ml-auto text-slate-600 text-xs flex items-center gap-1"><Clock className="w-3 h-3" />Temps réel</span>
                </div>

                <div className="flex-1 overflow-y-auto p-4 space-y-4" style={{ maxHeight: "calc(100vh - 400px)" }}>
                  {messages.map((msg, i) => (
                    <div key={i} className={`flex gap-3 ${msg.role === "user" ? "flex-row-reverse" : ""}`}>
                      <div className={`w-7 h-7 rounded-full flex items-center justify-center flex-shrink-0 ${msg.role === "ai" ? "bg-blue-600" : "bg-slate-700"}`}>
                        {msg.role === "ai" ? <Bot className="w-4 h-4 text-white" /> : <span className="text-xs text-slate-300">T</span>}
                      </div>
                      <div className={`max-w-xl ${msg.role === "user" ? "items-end" : "items-start"} flex flex-col gap-1`}>
                        <div className={`px-4 py-3 rounded-2xl text-sm leading-relaxed ${msg.role === "ai" ? "bg-slate-800 text-slate-300 rounded-tl-sm" : "bg-blue-600 text-white rounded-tr-sm"}`}>
                          {msg.role === "ai" ? formatMsg(msg.text) : <p>{msg.text}</p>}
                        </div>
                        <span className="text-slate-600 text-xs px-1">{msg.time}</span>
                      </div>
                    </div>
                  ))}
                  {isTyping && (
                    <div className="flex gap-3">
                      <div className="w-7 h-7 rounded-full bg-blue-600 flex items-center justify-center flex-shrink-0">
                        <Bot className="w-4 h-4 text-white" />
                      </div>
                      <div className="px-4 py-3 bg-slate-800 rounded-2xl rounded-tl-sm flex items-center gap-1.5">
                        {[0, 0.2, 0.4].map((d, i) => (
                          <div key={i} className="w-2 h-2 rounded-full bg-slate-500 animate-bounce" style={{ animationDelay: `${d}s` }} />
                        ))}
                      </div>
                    </div>
                  )}
                  <div ref={bottomRef} />
                </div>

                <div className="p-4 border-t border-slate-800">
                  <div className="flex gap-2">
                    <input
                      value={input}
                      onChange={e => setInput(e.target.value)}
                      onKeyDown={e => e.key === "Enter" && sendMessage()}
                      placeholder="Décrivez vos observations ou posez une question au moteur de diagnostic..."
                      className="flex-1 bg-slate-800 border border-slate-700 rounded-xl px-4 py-2.5 text-sm text-slate-200 placeholder-slate-500 focus:outline-none focus:border-blue-500 transition-colors"
                    />
                    <button
                      onClick={sendMessage}
                      disabled={!input.trim() || isTyping}
                      className="px-4 py-2.5 bg-blue-600 hover:bg-blue-500 disabled:opacity-40 disabled:cursor-not-allowed rounded-xl text-white transition-colors"
                    >
                      <Send className="w-4 h-4" />
                    </button>
                  </div>
                  <div className="flex gap-2 mt-2">
                    {["Défaut confirmé", "Besoin d'aide supplémentaire", "Générer le rapport"].map(q => (
                      <button
                        key={q}
                        onClick={() => { setInput(q); }}
                        className="text-xs px-2.5 py-1 bg-slate-800 border border-slate-700 rounded-lg text-slate-400 hover:text-slate-200 hover:border-slate-600 transition-colors"
                      >
                        {q}
                      </button>
                    ))}
                  </div>
                </div>
              </div>
            </>
          )}
        </div>
      </div>
    </div>
  );
}
