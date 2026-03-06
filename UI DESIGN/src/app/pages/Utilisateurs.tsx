import { useState } from "react";
import { Users, Plus, Edit2, Trash2, Shield, Eye, CheckCircle, XCircle, Search } from "lucide-react";

const ROLES = ["Administrateur", "Responsable", "Technicien ICT", "Technicien FCT", "Lecture seule"];

const PERMISSIONS: Record<string, string[]> = {
  "Administrateur": ["Gestion utilisateurs", "Import logs", "Visualisation", "Documents DIAG", "Diagnostic Fail", "Export", "Configuration"],
  "Responsable": ["Import logs", "Visualisation", "Documents DIAG", "Diagnostic Fail", "Export"],
  "Technicien ICT": ["Import logs", "Visualisation", "Diagnostic Fail"],
  "Technicien FCT": ["Import logs", "Visualisation", "Diagnostic Fail"],
  "Lecture seule": ["Visualisation"],
};

const ALL_PERMISSIONS = ["Gestion utilisateurs", "Import logs", "Visualisation", "Documents DIAG", "Diagnostic Fail", "Export", "Configuration"];

const INITIAL_USERS = [
  { id: 1, nom: "Benali Mohamed", email: "m.benali@ict-lab.dz", role: "Administrateur", statut: "Actif", dernierLogin: "28/12/2025 14:30", tests: 412 },
  { id: 2, nom: "Amrani Sofiane", email: "s.amrani@ict-lab.dz", role: "Technicien ICT", statut: "Actif", dernierLogin: "28/12/2025 14:18", tests: 287 },
  { id: 3, nom: "Oussama Khelifi", email: "k.oussama@ict-lab.dz", role: "Technicien ICT", statut: "Actif", dernierLogin: "28/12/2025 13:55", tests: 341 },
  { id: 4, nom: "Rachid Hamdi", email: "h.rachid@ict-lab.dz", role: "Technicien FCT", statut: "Actif", dernierLogin: "28/12/2025 13:22", tests: 198 },
  { id: 5, nom: "Fatima Zohra", email: "f.zohra@ict-lab.dz", role: "Responsable", statut: "Actif", dernierLogin: "27/12/2025 17:00", tests: 0 },
  { id: 6, nom: "Youcef Benamara", email: "y.benamara@ict-lab.dz", role: "Lecture seule", statut: "Inactif", dernierLogin: "10/12/2025 09:15", tests: 0 },
];

const roleColor: Record<string, string> = {
  "Administrateur": "bg-red-500/10 text-red-400 border border-red-500/20",
  "Responsable": "bg-violet-500/10 text-violet-400 border border-violet-500/20",
  "Technicien ICT": "bg-blue-500/10 text-blue-400 border border-blue-500/20",
  "Technicien FCT": "bg-cyan-500/10 text-cyan-400 border border-cyan-500/20",
  "Lecture seule": "bg-slate-600/20 text-slate-400 border border-slate-600/30",
};

type User = typeof INITIAL_USERS[0];

export function Utilisateurs() {
  const [users, setUsers] = useState(INITIAL_USERS);
  const [search, setSearch] = useState("");
  const [roleFilter, setRoleFilter] = useState("Tous");
  const [showModal, setShowModal] = useState(false);
  const [editUser, setEditUser] = useState<User | null>(null);
  const [selectedRole, setSelectedRole] = useState<string | null>(null);

  const [form, setForm] = useState({ nom: "", email: "", role: ROLES[2], statut: "Actif" });

  const filtered = users.filter(u => {
    if (search && !u.nom.toLowerCase().includes(search.toLowerCase()) && !u.email.toLowerCase().includes(search.toLowerCase())) return false;
    if (roleFilter !== "Tous" && u.role !== roleFilter) return false;
    return true;
  });

  const openCreate = () => {
    setEditUser(null);
    setForm({ nom: "", email: "", role: ROLES[2], statut: "Actif" });
    setShowModal(true);
  };

  const openEdit = (u: User) => {
    setEditUser(u);
    setForm({ nom: u.nom, email: u.email, role: u.role, statut: u.statut });
    setShowModal(true);
  };

  const saveUser = () => {
    if (!form.nom || !form.email) return;
    if (editUser) {
      setUsers(prev => prev.map(u => u.id === editUser.id ? { ...u, ...form } : u));
    } else {
      setUsers(prev => [...prev, { id: Date.now(), ...form, dernierLogin: "—", tests: 0 }]);
    }
    setShowModal(false);
  };

  const deleteUser = (id: number) => {
    setUsers(prev => prev.filter(u => u.id !== id));
  };

  return (
    <div className="space-y-5 max-w-7xl mx-auto">
      {/* Stats */}
      <div className="grid grid-cols-2 sm:grid-cols-4 gap-3">
        {[
          { label: "Total utilisateurs", val: users.length, color: "text-slate-200" },
          { label: "Actifs", val: users.filter(u => u.statut === "Actif").length, color: "text-green-400" },
          { label: "Inactifs", val: users.filter(u => u.statut === "Inactif").length, color: "text-slate-500" },
          { label: "Rôles", val: ROLES.length, color: "text-blue-400" },
        ].map(s => (
          <div key={s.label} className="bg-slate-900 border border-slate-800 rounded-xl p-4 text-center">
            <p className={`text-2xl font-bold ${s.color}`}>{s.val}</p>
            <p className="text-slate-500 text-xs mt-0.5">{s.label}</p>
          </div>
        ))}
      </div>

      <div className="grid grid-cols-1 lg:grid-cols-3 gap-4">
        {/* User table */}
        <div className="lg:col-span-2 bg-slate-900 border border-slate-800 rounded-xl overflow-hidden">
          <div className="flex items-center justify-between gap-3 p-4 border-b border-slate-800 flex-wrap">
            <div className="flex items-center gap-2">
              <div className="relative">
                <Search className="absolute left-3 top-1/2 -translate-y-1/2 w-3.5 h-3.5 text-slate-400" />
                <input
                  value={search}
                  onChange={e => setSearch(e.target.value)}
                  placeholder="Rechercher..."
                  className="bg-slate-800 border border-slate-700 rounded-lg pl-8 pr-3 py-1.5 text-sm text-slate-200 placeholder-slate-500 focus:outline-none focus:border-blue-500 w-44"
                />
              </div>
              <select
                value={roleFilter}
                onChange={e => setRoleFilter(e.target.value)}
                className="appearance-none bg-slate-800 border border-slate-700 rounded-lg px-3 py-1.5 text-sm text-slate-300 focus:outline-none focus:border-blue-500"
              >
                {["Tous", ...ROLES].map(r => <option key={r}>{r}</option>)}
              </select>
            </div>
            <button
              onClick={openCreate}
              className="flex items-center gap-2 px-3 py-1.5 bg-blue-600 hover:bg-blue-500 rounded-lg text-white text-sm transition-colors font-medium"
            >
              <Plus className="w-4 h-4" /> Ajouter
            </button>
          </div>
          <div className="overflow-x-auto">
            <table className="w-full">
              <thead>
                <tr className="border-b border-slate-800 bg-slate-800/30">
                  {["Utilisateur", "Rôle", "Statut", "Dernier login", "Tests", ""].map(h => (
                    <th key={h} className="text-left text-slate-400 px-4 py-2.5 whitespace-nowrap" style={{ fontSize: "0.75rem" }}>{h}</th>
                  ))}
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-800">
                {filtered.map(u => (
                  <tr key={u.id} className="hover:bg-slate-800/40 transition-colors">
                    <td className="px-4 py-3">
                      <div className="flex items-center gap-2.5">
                        <div className="w-8 h-8 rounded-full bg-blue-600/20 flex items-center justify-center flex-shrink-0">
                          <span className="text-blue-400 font-semibold" style={{ fontSize: "0.65rem" }}>
                            {u.nom.split(" ").map(n => n[0]).join("").slice(0, 2)}
                          </span>
                        </div>
                        <div>
                          <p className="text-slate-200 text-sm font-medium">{u.nom}</p>
                          <p className="text-slate-500 text-xs">{u.email}</p>
                        </div>
                      </div>
                    </td>
                    <td className="px-4 py-3">
                      <span className={`text-xs px-2 py-0.5 rounded-full font-medium whitespace-nowrap ${roleColor[u.role]}`}>{u.role}</span>
                    </td>
                    <td className="px-4 py-3">
                      <span className={`flex items-center gap-1.5 text-xs font-medium w-fit ${u.statut === "Actif" ? "text-green-400" : "text-slate-500"}`}>
                        {u.statut === "Actif" ? <CheckCircle className="w-3.5 h-3.5" /> : <XCircle className="w-3.5 h-3.5" />}
                        {u.statut}
                      </span>
                    </td>
                    <td className="px-4 py-3 text-slate-500 text-xs">{u.dernierLogin}</td>
                    <td className="px-4 py-3 text-slate-400 text-sm">{u.tests || "—"}</td>
                    <td className="px-4 py-3">
                      <div className="flex items-center gap-1">
                        <button onClick={() => setSelectedRole(u.role)} className="p-1.5 rounded text-slate-500 hover:text-blue-400 transition-colors" title="Permissions">
                          <Eye className="w-4 h-4" />
                        </button>
                        <button onClick={() => openEdit(u)} className="p-1.5 rounded text-slate-500 hover:text-amber-400 transition-colors" title="Modifier">
                          <Edit2 className="w-4 h-4" />
                        </button>
                        <button onClick={() => deleteUser(u.id)} className="p-1.5 rounded text-slate-500 hover:text-red-400 transition-colors" title="Supprimer">
                          <Trash2 className="w-4 h-4" />
                        </button>
                      </div>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </div>

        {/* Roles & Permissions */}
        <div className="bg-slate-900 border border-slate-800 rounded-xl p-5">
          <div className="flex items-center gap-2 mb-4">
            <Shield className="w-4 h-4 text-blue-400" />
            <h2 className="text-white font-semibold text-sm">Rôles & Permissions</h2>
          </div>
          <div className="space-y-3">
            {ROLES.map(role => (
              <div
                key={role}
                onClick={() => setSelectedRole(selectedRole === role ? null : role)}
                className={`p-3 rounded-xl border cursor-pointer transition-all ${selectedRole === role ? "border-blue-500 bg-blue-600/5" : "border-slate-800 hover:border-slate-700 bg-slate-800/30"}`}
              >
                <div className="flex items-center justify-between">
                  <span className={`text-xs px-2 py-0.5 rounded-full font-medium ${roleColor[role]}`}>{role}</span>
                  <span className="text-slate-500 text-xs">{users.filter(u => u.role === role).length} user(s)</span>
                </div>
                {selectedRole === role && (
                  <div className="mt-3 pt-2 border-t border-slate-700 space-y-1.5">
                    {ALL_PERMISSIONS.map(p => {
                      const has = PERMISSIONS[role]?.includes(p);
                      return (
                        <div key={p} className={`flex items-center gap-2 text-xs ${has ? "text-slate-300" : "text-slate-600"}`}>
                          {has ? <CheckCircle className="w-3.5 h-3.5 text-green-400 flex-shrink-0" /> : <XCircle className="w-3.5 h-3.5 text-slate-700 flex-shrink-0" />}
                          {p}
                        </div>
                      );
                    })}
                  </div>
                )}
              </div>
            ))}
          </div>
        </div>
      </div>

      {/* Modal */}
      {showModal && (
        <div className="fixed inset-0 bg-black/60 flex items-center justify-center z-50 p-4">
          <div className="bg-slate-900 border border-slate-700 rounded-2xl p-6 w-full max-w-md">
            <div className="flex items-center justify-between mb-5">
              <h3 className="text-white font-semibold">{editUser ? "Modifier l'utilisateur" : "Nouvel utilisateur"}</h3>
              <button onClick={() => setShowModal(false)} className="text-slate-400 hover:text-slate-200">✕</button>
            </div>
            <div className="space-y-4">
              {[
                { label: "Nom complet", key: "nom", type: "text", placeholder: "Ex: Benali Mohamed" },
                { label: "Adresse email", key: "email", type: "email", placeholder: "Ex: m.benali@ict-lab.dz" },
              ].map(f => (
                <div key={f.key}>
                  <label className="block text-slate-400 text-sm mb-1.5">{f.label}</label>
                  <input
                    type={f.type}
                    value={(form as any)[f.key]}
                    onChange={e => setForm(prev => ({ ...prev, [f.key]: e.target.value }))}
                    placeholder={f.placeholder}
                    className="w-full bg-slate-800 border border-slate-700 rounded-lg px-3 py-2 text-sm text-slate-200 placeholder-slate-500 focus:outline-none focus:border-blue-500"
                  />
                </div>
              ))}
              <div>
                <label className="block text-slate-400 text-sm mb-1.5">Rôle</label>
                <select
                  value={form.role}
                  onChange={e => setForm(prev => ({ ...prev, role: e.target.value }))}
                  className="w-full bg-slate-800 border border-slate-700 rounded-lg px-3 py-2 text-sm text-slate-300 focus:outline-none focus:border-blue-500"
                >
                  {ROLES.map(r => <option key={r}>{r}</option>)}
                </select>
              </div>
              <div>
                <label className="block text-slate-400 text-sm mb-1.5">Statut</label>
                <div className="flex gap-2">
                  {["Actif", "Inactif"].map(s => (
                    <button
                      key={s}
                      onClick={() => setForm(prev => ({ ...prev, statut: s }))}
                      className={`flex-1 py-2 rounded-lg text-sm border transition-colors ${form.statut === s ? "bg-blue-600/20 border-blue-500 text-blue-400" : "bg-slate-800 border-slate-700 text-slate-400 hover:border-slate-600"}`}
                    >
                      {s}
                    </button>
                  ))}
                </div>
              </div>
            </div>
            <div className="flex gap-3 mt-5 pt-4 border-t border-slate-800">
              <button onClick={() => setShowModal(false)} className="flex-1 py-2 border border-slate-700 rounded-lg text-slate-400 text-sm hover:bg-slate-800 transition-colors">
                Annuler
              </button>
              <button onClick={saveUser} className="flex-1 py-2 bg-blue-600 hover:bg-blue-500 rounded-lg text-white text-sm font-medium transition-colors">
                {editUser ? "Mettre à jour" : "Créer l'utilisateur"}
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}
