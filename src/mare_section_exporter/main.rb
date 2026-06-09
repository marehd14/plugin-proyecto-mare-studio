# encoding: UTF-8
# main.rb — Plugin Mare Section Exporter (vistas del proyecto completo)
# SketchUp 2025 (Ruby 3.2)
# ---------------------------------------------------------------------------
#
# COMPORTAMIENTO:
#   - Barra de herramientas con dos comandos:
#       * "Planta e isométricas": exporta la planta (desde arriba) y 4
#         isométricas (una por esquina), en proyección paralela.
#       * "Exportar escenas a JPG": recorre todas las escenas (Scenes/Pages)
#         del modelo y exporta cada una a JPG con fondo blanco. El encuadre
#         de cada foto es el que el usuario guardó en la escena.
#   - Todo sólido, fondo blanco.
# ---------------------------------------------------------------------------

require 'sketchup.rb'

module MareStudio
  module SectionExporter

    IMG_WIDTH       = 1600
    IMG_HEIGHT      = 1200
    PERSP_FOV       = 60     # campo de visión en grados para los alzados

    # =====================================================================
    # Planta + 4 isométricas (proyección paralela), del proyecto completo.
    # =====================================================================
    def self.export_plan_iso
      model = Sketchup.active_model
      return UI.messagebox('No hay ningún modelo abierto.') unless model
      if model.entities.length.zero?
        return UI.messagebox('El modelo está vacío, no hay nada que exportar.')
      end

      folder = UI.select_directory(title: 'Carpeta donde guardar planta e isométricas')
      return unless folder
      prefix = UI.inputbox(['Nombre del proyecto (prefijo):'], ['Proyecto'],
                           'Mare – Exportar planta e isométricas')
      prefix = (prefix && prefix[0] && !prefix[0].strip.empty?) ? sanitize(prefix[0].strip) : 'Proyecto'

      view = model.active_view
      bb = model.bounds
      center = bb.center
      diag = Math.sqrt(bb.width**2 + bb.depth**2 + bb.height**2)
      diag = 1.m if diag < 1.m
      dist = diag * 5.0
      world_z = Geom::Vector3d.new(0, 0, 1)

      orig_xray   = model.rendering_options['ModelTransparency']
      orig_bg     = model.rendering_options['BackgroundColor']
      orig_sky    = model.rendering_options['DrawHorizon'] rescue nil
      orig_ground = model.rendering_options['DrawGround'] rescue nil
      orig_guides = model.rendering_options['HideConstructionGeometry'] rescue nil
      orig_camera = view.camera.clone

      exported = []

      begin
        model.rendering_options['ModelTransparency'] = false
        model.rendering_options['BackgroundColor']   = Sketchup::Color.new(255, 255, 255)
        model.rendering_options['DrawHorizon']  = false rescue nil
        model.rendering_options['DrawGround']   = false rescue nil
        model.rendering_options['DrawUnderground'] = false rescue nil
        model.rendering_options['DisplaySketchAxes'] = false rescue nil
        model.rendering_options['HideConstructionGeometry'] = true rescue nil

        cam = view.camera
        cam.perspective = false
        cam.aspect_ratio = IMG_WIDTH.to_f / IMG_HEIGHT.to_f

        shots = [
          ['planta', Geom::Vector3d.new(0, 0, 1), Geom::Vector3d.new(0, 1, 0)],
          ['iso_1',  Geom::Vector3d.new(-1, -1, 1), world_z],
          ['iso_2',  Geom::Vector3d.new( 1, -1, 1), world_z],
          ['iso_3',  Geom::Vector3d.new( 1,  1, 1), world_z],
          ['iso_4',  Geom::Vector3d.new(-1,  1, 1), world_z]
        ]

        shots.each do |suffix, dir, up|
          begin
            d = dir.clone; d.normalize!
            cam.set(center.offset(d, dist), center, up)
            view.zoom_extents
            cam.height = cam.height * 1.1 if cam.height
            view.invalidate
            filepath = File.join(folder, "#{prefix}_#{suffix}.jpg")
            view.write_image(
              filename: filepath, width: IMG_WIDTH, height: IMG_HEIGHT,
              antialias: true, compression: 0.9, transparent: false
            )
            exported << "#{prefix}_#{suffix}.jpg" if File.exist?(filepath)
          rescue => e
            puts "[Mare Section] Error en '#{suffix}': #{e.message}"
          end
        end

      ensure
        model.rendering_options['ModelTransparency'] = orig_xray
        model.rendering_options['BackgroundColor']   = orig_bg
        model.rendering_options['DrawHorizon'] = orig_sky unless orig_sky.nil?
        model.rendering_options['DrawGround']  = orig_ground unless orig_ground.nil?
        model.rendering_options['HideConstructionGeometry'] = orig_guides unless orig_guides.nil?
        view.camera.set(orig_camera.eye, orig_camera.target, orig_camera.up)
        view.camera.perspective = orig_camera.perspective?
        view.camera.aspect_ratio = 0.0
        view.invalidate
      end

      UI.messagebox("#{exported.length} vista(s) exportada(s) en:\n#{folder}\n\n" + exported.join("\n"))
    end

    def self.sanitize(name)
      name.gsub(/[\/\\:\*\?"<>\|]/, '_')
    end

    # =====================================================================
    # Exporta TODAS las escenas (Scenes/Pages) del modelo a JPG. El usuario
    # encuadra cada escena a su gusto; el plugin sólo fuerza fondo blanco y
    # exporta. NO oculta textos (se respetan tal como estén en cada escena).
    # =====================================================================
    def self.export_scenes
      model = Sketchup.active_model
      return UI.messagebox('No hay ningún modelo abierto.') unless model

      pages = model.pages
      if pages.count.zero?
        return UI.messagebox('No hay escenas en el modelo.' \
                             "\n\nCrea escenas en Ventana → Escenas (botón +) y vuelve a intentarlo.")
      end

      folder = UI.select_directory(title: 'Carpeta donde guardar las fotos de las escenas')
      return unless folder

      prefix = UI.inputbox(['Prefijo (opcional):'], [''], 'Mare – Exportar escenas')
      prefix = (prefix && prefix[0]) ? sanitize(prefix[0].strip) : ''

      view = model.active_view

      orig_xray   = model.rendering_options['ModelTransparency']
      orig_bg     = model.rendering_options['BackgroundColor']
      orig_sky    = model.rendering_options['DrawHorizon'] rescue nil
      orig_ground = model.rendering_options['DrawGround'] rescue nil
      orig_under  = model.rendering_options['DrawUnderground'] rescue nil
      orig_page   = pages.selected_page

      # Desactivar la transición animada entre escenas: si no, write_image
      # captura la cámara a medio camino (cámara equivocada).
      page_opts  = model.options['PageOptions'] rescue nil
      orig_trans = page_opts ? page_opts['ShowTransition'] : nil
      page_opts['ShowTransition'] = false if page_opts

      exported = []

      begin
        pages.each do |page|
          begin
            # Aplicar la escena (cámara, estilo, cortes, etiquetas, etc.).
            pages.selected_page = page

            # Fijar la cámara de la escena de forma EXPLÍCITA e instantánea,
            # para no depender de la transición animada.
            pc = page.camera
            if pc
              view.camera.set(pc.eye, pc.target, pc.up)
              view.camera.perspective = pc.perspective?
              view.camera.fov = pc.fov if pc.perspective?
            end
            view.invalidate

            # Forzar fondo blanco limpio DESPUÉS de aplicar la escena, para que
            # la escena no lo sobrescriba con su propio estilo.
            model.rendering_options['ModelTransparency'] = false
            model.rendering_options['BackgroundColor']   = Sketchup::Color.new(255, 255, 255)
            model.rendering_options['DrawHorizon']    = false rescue nil
            model.rendering_options['DrawGround']     = false rescue nil
            model.rendering_options['DrawUnderground'] = false rescue nil
            view.invalidate

            name  = sanitize(page.name.to_s)
            name  = "escena_#{exported.length + 1}" if name.empty?
            fname = prefix.empty? ? "#{name}.jpg" : "#{prefix}_#{name}.jpg"
            filepath = File.join(folder, fname)
            view.write_image(
              filename: filepath, width: IMG_WIDTH, height: IMG_HEIGHT,
              antialias: true, compression: 0.9, transparent: false
            )
            exported << fname if File.exist?(filepath)
          rescue => e
            puts "[Mare Section] Error en escena '#{page.name}': #{e.message}"
          end
        end
      ensure
        model.rendering_options['ModelTransparency'] = orig_xray
        model.rendering_options['BackgroundColor']   = orig_bg
        model.rendering_options['DrawHorizon'] = orig_sky unless orig_sky.nil?
        model.rendering_options['DrawGround']  = orig_ground unless orig_ground.nil?
        model.rendering_options['DrawUnderground'] = orig_under unless orig_under.nil?
        page_opts['ShowTransition'] = orig_trans if page_opts && !orig_trans.nil?
        pages.selected_page = orig_page if orig_page
        view.invalidate
      end

      UI.messagebox("#{exported.length} escena(s) exportada(s) en:\n#{folder}\n\n" + exported.join("\n"))
    end

    # =====================================================================
    # UI: barra de herramientas y menú.
    # =====================================================================
    unless file_loaded?(__FILE__)
      cmd_pi = UI::Command.new('Planta e isométricas') { export_plan_iso }
      cmd_pi.tooltip = 'Mare – Exportar planta y 4 isométricas del proyecto'
      cmd_pi.status_bar_text = 'Exporta la planta (desde arriba) y 4 isométricas.'

      cmd_sc = UI::Command.new('Exportar escenas a JPG') { export_scenes }
      cmd_sc.tooltip = 'Mare – Exportar todas las escenas a JPG (fondo blanco)'
      cmd_sc.status_bar_text = 'Recorre todas las escenas del modelo y las exporta a JPG.'

      icon_dir = File.dirname(__FILE__)

      # Ícono propio para cada comando, para distinguirlos de un vistazo.
      pi_s = File.join(icon_dir, 'icon_plan_16.png')
      pi_l = File.join(icon_dir, 'icon_plan_24.png')
      sc_s = File.join(icon_dir, 'icon_scenes_16.png')
      sc_l = File.join(icon_dir, 'icon_scenes_24.png')

      cmd_pi.small_icon = pi_s if File.exist?(pi_s)
      cmd_pi.large_icon = pi_l if File.exist?(pi_l)
      cmd_sc.small_icon = sc_s if File.exist?(sc_s)
      cmd_sc.large_icon = sc_l if File.exist?(sc_l)

      toolbar = UI::Toolbar.new('Mare Proyecto')
      toolbar.add_item(cmd_pi)
      toolbar.add_item(cmd_sc)
      toolbar.restore

      menu = UI.menu('Plugins')
      menu.add_item(cmd_pi)
      menu.add_item(cmd_sc)

      file_loaded(__FILE__)
    end

  end
end
