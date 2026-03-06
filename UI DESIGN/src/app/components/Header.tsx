import { Menu, Bell, Search, Shield } from "lucide-react";
import { useLocation } from "react-router";

const pageMeta: Record<string, { title: string; subtitle: string }> = {
  "/": { title: "Tableau de bord", subtitle: "Vue générale des tests ICT/FCT" },
  "/logs": { title: "Gestion des Logs ICT/FCT", subtitle: "Importation, consultation et filtrage des logs" },
  "/analyse": { title: "Analyse & Visualisation", subtitle: "Nuages de points et comparaisons de séries" },
  "/documents": { title: "Documents DIAG ICT & FCT", subtitle: "Génération et archivage des documents" },
  "/diagnostic": { title: "Diagnostic Produits Fail", subtitle: "Diagnostic intelligent assisté par IA" },
  "/utilisateurs": { title: "Gestion des Utilisateurs", subtitle: "Rôles, permissions et accès" },
};

interface HeaderProps {
  onToggleSidebar: () => void;
}

export function Header({ onToggleSidebar }: HeaderProps) {
  const location = useLocation();
  const page = pageMeta[location.pathname] ?? { title: "ICT LogDiag", subtitle: "" };

  return (
    <header className="flex items-center justify-between px-6 py-3.5 bg-slate-900 border-b border-slate-800 flex-shrink-0">
      <div className="flex items-center gap-4">
        <button
          onClick={onToggleSidebar}
          className="p-1.5 rounded-lg text-slate-400 hover:bg-slate-800 hover:text-slate-100 transition-colors"
        >
          <Menu className="w-5 h-5" />
        </button>
        <div>
          <h1 className="text-white font-semibold text-base">{page.title}</h1>
          <p className="text-slate-400" style={{ fontSize: "0.75rem" }}>{page.subtitle}</p>
        </div>
      </div>

      <div className="flex items-center gap-2.5">
        <div className="relative hidden md:block">
          <Search className="absolute left-3 top-1/2 -translate-y-1/2 w-3.5 h-3.5 text-slate-400" />
          <input
            type="text"
            placeholder="Rechercher..."
            className="bg-slate-800 border border-slate-700 rounded-lg pl-8 pr-4 py-1.5 text-sm text-slate-200 placeholder-slate-500 focus:outline-none focus:border-blue-500 w-48 transition-colors"
          />
        </div>

        <div className="flex items-center gap-1.5 px-2.5 py-1 bg-green-500/10 border border-green-500/20 rounded-full">
          <div className="w-1.5 h-1.5 rounded-full bg-green-400 animate-pulse" />
          <span className="text-green-400" style={{ fontSize: "0.7rem" }}>Système actif</span>
        </div>

        <button className="relative p-2 rounded-lg text-slate-400 hover:bg-slate-800 hover:text-slate-100 transition-colors">
          <Bell className="w-4 h-4" />
          <span className="absolute top-1.5 right-1.5 w-2 h-2 bg-red-500 rounded-full border border-slate-900"></span>
        </button>

        <div className="flex items-center gap-2 pl-2 border-l border-slate-800">
          <Shield className="w-3.5 h-3.5 text-blue-400" />
          <span className="text-slate-400 text-xs">Admin</span>
        </div>
      </div>
    </header>
  );
}
