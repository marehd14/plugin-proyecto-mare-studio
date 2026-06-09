# mare_section_exporter.rb
# Cargador del plugin. Colocar este archivo Y la carpeta "mare_section_exporter"
# dentro de la carpeta Plugins de SketchUp.
#
# SketchUp 2025 (Ruby 3.2)
# Autor: Mare Studio
# ---------------------------------------------------------------------------

require 'sketchup.rb'
require 'extensions.rb'

module MareStudio
  module SectionExporter

    PLUGIN_ID   = 'mare_section_exporter'.freeze
    PLUGIN_NAME = 'Mare – Exportar Proyecto (Planta/Alzados)'.freeze

    ext = SketchupExtension.new(
      PLUGIN_NAME,
      File.join(File.dirname(__FILE__), PLUGIN_ID, 'main.rb')
    )

    ext.version     = '1.0.0'
    ext.creator     = 'Mare Studio'
    ext.copyright   = "© #{Time.now.year} Mare Studio"
    ext.description = 'Exporta vistas del proyecto completo: planta, 4 alzados '\
                      '(las 4 paredes) e isométrica general, en JPG.'

    Sketchup.register_extension(ext, true)

  end
end
