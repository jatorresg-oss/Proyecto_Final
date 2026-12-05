/**
 * Listado de viajes (Día 13).
 * Consume ms-viajes (8005) para las programaciones y sus propios servicios a
 * los catálogos de conductores, vehículos y rutas. Los datos de la API siempre
 * se insertan como texto, nunca como HTML.
 *
 * Este listado solo permite consultar y abrir el detalle del viaje. Las
 * acciones de reprogramar y eliminar viven únicamente en viaje-detalle.html.
 */

const ESTADOS_VIAJE = {
  programado: "Programado",
  en_transito: "En tránsito",
  retrasado: "Retrasado",
  finalizado: "Finalizado",
  cancelado: "Cancelado",
};

const catalogos = {
  conductores: new Map(),
  vehiculos: new Map(),
  rutas: new Map(),
};

let dom = {};

if (Session.requireAuth()) {
  initViajes();
}

async function initViajes() {
  const valid = await Session.validateSession();
  if (!valid) {
    return;
  }

  dom = {
    userName: document.getElementById("userName"),
    pageMessage: document.getElementById("pageMessage"),
    filtros: document.forms["filtrosForm"],
    body: document.getElementById("viajesBody"),
    logoutBtn: document.getElementById("logoutBtn"),
  };

  const user = Session.getUser() || {};
  dom.userName.textContent = user.nombre || user.usuario || user.correo || "Usuario";

  dom.logoutBtn.addEventListener("click", async (event) => {
    const button = event.currentTarget;
    button.disabled = true;
    button.textContent = "Cerrando sesión…";
    await Session.logout();
  });

  dom.filtros.addEventListener("submit", async (event) => {
    event.preventDefault();
    await cargarViajes();
  });

  document.getElementById("limpiarFiltros").addEventListener("click", async () => {
    dom.filtros.reset();
    UI.limpiarMensaje(dom.pageMessage);
    await cargarViajes();
  });

  // Primero los catálogos y después el listado, para que la tabla muestre los
  // nombres de conductor, vehículo y ruta en la primera pintada.
  await cargarCatalogos();
  await cargarViajes();
}

/** Los catálogos son auxiliares: si uno falla se muestran solo los IDs. */
async function cargarCatalogos() {
  const resultados = await Promise.allSettled([
    Api.conductores.listar(),
    Api.vehiculos.listar(),
    Api.rutas.listar(),
  ]);

  const listas = resultados.map((resultado) =>
    resultado.status === "fulfilled" && Array.isArray(resultado.value) ? resultado.value : []
  );

  catalogos.conductores = new Map(listas[0].map((item) => [Number(item.id), item]));
  catalogos.vehiculos = new Map(listas[1].map((item) => [Number(item.id), item]));
  catalogos.rutas = new Map(listas[2].map((item) => [Number(item.id), item]));

  llenarSelectFiltro(
    dom.filtros.elements["conductor_id"],
    listas[0],
    etiquetaConductor,
    "Todos los conductores"
  );
  llenarSelectFiltro(
    dom.filtros.elements["vehiculo_id"],
    listas[1],
    etiquetaVehiculo,
    "Todos los vehículos"
  );
  llenarSelectFiltro(
    dom.filtros.elements["ruta_id"],
    listas[2],
    etiquetaRuta,
    "Todas las rutas"
  );
}

/** Llena un select de filtros conservando una opción inicial "todos". */
function llenarSelectFiltro(select, items, etiqueta, textoInicial) {
  select.textContent = "";

  const inicial = document.createElement("option");
  inicial.value = "";
  inicial.textContent = textoInicial;
  select.appendChild(inicial);

  Array.from(items).forEach((item) => {
    const option = document.createElement("option");
    option.value = String(item.id);
    option.textContent = etiqueta(item);
    select.appendChild(option);
  });
}

async function cargarViajes(limpiarMensajeAlCargar = true) {
  const datos = new FormData(dom.filtros);
  const filtros = {};

  for (const clave of ["conductor_id", "vehiculo_id", "ruta_id", "estado", "fecha"]) {
    const valor = String(datos.get(clave) || "").trim();
    if (valor !== "") {
      filtros[clave] = valor;
    }
  }

  try {
    const viajes = await Api.viajes.listar(filtros);
    renderTabla(Array.isArray(viajes) ? viajes : []);
    if (limpiarMensajeAlCargar) {
      UI.limpiarMensaje(dom.pageMessage);
    }
  } catch (error) {
    renderTabla([]);
    UI.mostrarMensaje(
      dom.pageMessage,
      error.message || "No fue posible cargar los viajes.",
      "error"
    );
  }
}

function renderTabla(viajes) {
  dom.body.textContent = "";

  if (viajes.length === 0) {
    dom.body.appendChild(UI.filaVacia(8, "No hay viajes que coincidan con la búsqueda."));
    return;
  }

  const fragmento = document.createDocumentFragment();

  viajes.forEach((viaje) => {
    const fila = document.createElement("tr");
    fila.appendChild(UI.celdaTexto(viaje.id));
    fila.appendChild(UI.celdaTexto(nombreConductor(viaje.conductor_id)));
    fila.appendChild(UI.celdaTexto(nombreVehiculo(viaje.vehiculo_id)));
    fila.appendChild(UI.celdaTexto(nombreRuta(viaje.ruta_id)));

    const salida = document.createElement("td");
    salida.textContent = String(viaje.fecha_salida || "").slice(0, 10);
    if (viaje.hora_salida) {
      const hora = document.createElement("span");
      hora.className = "cell-note";
      hora.textContent = String(viaje.hora_salida).slice(0, 5);
      salida.appendChild(hora);
    }
    fila.appendChild(salida);

    fila.appendChild(UI.celdaTexto(String(viaje.fecha_estimada_llegada || "").slice(0, 10)));

    const estado = viaje.estado || "programado";
    const celdaEstado = document.createElement("td");
    celdaEstado.appendChild(UI.crearBadge(ESTADOS_VIAJE[estado] || estado, `estado-${estado}`));
    fila.appendChild(celdaEstado);

    const acciones = document.createElement("td");
    acciones.className = "acciones";
    const enlace = document.createElement("a");
    enlace.className = "btn-small btn-primary";
    enlace.href = `viaje-detalle.html?id=${encodeURIComponent(viaje.id)}`;
    enlace.textContent = "Ver detalle";
    acciones.appendChild(enlace);
    fila.appendChild(acciones);

    fragmento.appendChild(fila);
  });

  dom.body.appendChild(fragmento);
}

function nombreConductor(id) {
  const conductor = catalogos.conductores.get(Number(id));
  if (!conductor) {
    return `Conductor #${id || "?"}`;
  }
  return `${conductor.nombres || ""} ${conductor.apellidos || ""}`.trim() || `Conductor #${id}`;
}

function nombreVehiculo(id) {
  const vehiculo = catalogos.vehiculos.get(Number(id));
  return vehiculo ? vehiculo.placa || `Vehículo #${id}` : `Vehículo #${id || "?"}`;
}

function nombreRuta(id) {
  const ruta = catalogos.rutas.get(Number(id));
  return ruta
    ? `${ruta.ciudad_origen || "?"} → ${ruta.ciudad_destino || "?"}`
    : `Ruta #${id || "?"}`;
}

/* Etiquetas para las listas de filtros (reciben el registro completo). */
function etiquetaConductor(conductor) {
  return `${conductor.nombres || ""} ${conductor.apellidos || ""}`.trim() || `Conductor #${conductor.id}`;
}

function etiquetaVehiculo(vehiculo) {
  return `${vehiculo.placa || `Vehículo #${vehiculo.id}`}${vehiculo.tipo_vehiculo ? ` · ${vehiculo.tipo_vehiculo}` : ""}`;
}

function etiquetaRuta(ruta) {
  return `${ruta.ciudad_origen || "?"} → ${ruta.ciudad_destino || "?"}`;
}
