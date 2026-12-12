// =====================================================================
// datos.js: ÚNICO archivo que habla con Supabase.
// Las páginas solo usan las funciones exportadas aquí.
// La clave "publishable" es pública a propósito: la protege la RLS.
// =====================================================================

import { createClient } from 'https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2.49.4/+esm';

const SUPABASE_URL = 'https://elostxnqxslhxbbqdohl.supabase.co';
const SUPABASE_CLAVE = 'sb_publishable_dxsU3xB3-IjFYxXmwL_1WQ_e_TG2bLJ';
const BUCKET_FOTOS = 'fotos';

const supabase = createClient(SUPABASE_URL, SUPABASE_CLAVE);

// Si Supabase devuelve error, lo lanza para que la página muestre su aviso.
function comprobar({ data, error }) {
  if (error) throw new Error(error.message);
  return data;
}

// Proyectos publicados, para el catálogo: destacados primero, después por
// "orden" y, si no lo tienen, por año (más reciente primero).
// Filtra publicado = true aunque la RLS ya lo haga: si una editora tiene la
// sesión abierta en este navegador, en la web pública no debe ver borradores.
export async function listarProyectos() {
  return comprobar(
    await supabase
      .from('proyectos')
      .select('id, titulo, municipio, region, servicio_id, resumen, foto_portada, anio, destacado, proyecto_tecnicas(tecnica_id)')
      .eq('publicado', true)
      .order('destacado', { ascending: false })
      .order('orden', { ascending: true, nullsFirst: false })
      .order('anio', { ascending: false, nullsFirst: false })
      .order('id', { ascending: false })
  );
}

// Un proyecto publicado con su servicio y sus técnicas, para la ficha.
// Devuelve null si no existe o no está publicado.
export async function obtenerProyecto(id) {
  return comprobar(
    await supabase
      .from('proyectos')
      .select('*, servicios(nombre), proyecto_tecnicas(tecnicas(nombre))')
      .eq('id', id)
      .eq('publicado', true)
      .maybeSingle()
  );
}

export async function listarServicios() {
  return comprobar(await supabase.from('servicios').select('id, nombre').order('id'));
}

export async function listarTecnicas() {
  return comprobar(await supabase.from('tecnicas').select('id, nombre').order('nombre'));
}

// Dirección web pública de una foto del bucket a partir de su ruta.
export function urlFoto(ruta) {
  return supabase.storage.from(BUCKET_FOTOS).getPublicUrl(ruta).data.publicUrl;
}
