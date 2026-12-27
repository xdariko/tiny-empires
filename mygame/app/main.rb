require 'app/hex/hex.rb'
require 'app/hex/hex_map.rb'
require 'app/hex/camera.rb'
require 'app/hex/map_view.rb'
require 'app/map_lab.rb'

class Game
  attr_dr

  PAN_SPEED = 12
  ZOOM_STEP = 1.1

  HOVER_COLOR    = { r: 163, g: 177, b: 138 }
  LINE_COLOR     = { r: 214, g: 162, b: 76 }
  SELECTED_COLOR = { r: 244, g: 211, b: 94 }
  TEXT_COLOR     = { r: 230, g: 230, b: 230 }

  def initialize
    @map = HexMap.new cols: 40, rows: 25, hex_size: 32
    @lab = MapLab.new(@map)
    fit_map
  end

  def fit_map
    @camera = Camera.new x: @map.bounds.w / 2, y: @map.bounds.h / 2, zoom: 0.4
    @camera.pan((Camera::SCREEN_W - MapLab::LEFT) / 2, 0)
    @view = MapView.new @map, @camera
  end

  def tick
    input
    render
  end

  def input
    mouse = inputs.mouse
    if @lab.input(inputs)
      @last_mouse = nil
      @hovered = nil
      return
    end
    fit_map if inputs.keyboard.key_down.space

    @camera.pan inputs.left_right * PAN_SPEED, inputs.up_down * PAN_SPEED
    if mouse.button_right && @last_mouse
      @camera.pan @last_mouse.x - mouse.x, @last_mouse.y - mouse.y
    end
    @last_mouse = { x: mouse.x, y: mouse.y }

    @camera.zoom_at mouse.x, mouse.y, ZOOM_STEP**mouse.wheel.y if mouse.wheel
    @camera.clamp_to @map.bounds

    point = @camera.to_world mouse.x, mouse.y
    @hovered = @map.at_pixel point.x, point.y
    @selected = @hovered if mouse.key_down.left
  end

  def render
    outputs.background_color = [20, 24, 32]
    @view.render(outputs) { |cell| @lab.color(cell) }

    if @selected && @hovered
      Hex.line(@selected, @hovered).each do |hex|
        cell = @map.at hex
        @view.outline outputs, cell, LINE_COLOR if cell
      end
    elsif @hovered
      @view.outline outputs, @hovered, HOVER_COLOR
    end

    if @selected
      @view.outline outputs, @selected, SELECTED_COLOR
    end

    render_info
    @lab.render(outputs, inputs.mouse)
  end

  def render_info
    recipe = @lab.result[:recipe]
    outputs.primitives << { x: 0, y: 646, w: MapLab::LEFT, h: 74, path: :solid, **MapLab::PANEL }
    outputs.primitives << { x: 28, y: 700, text: "TINY EMPIRES", size_px: 26, **MapLab::GOLD }
    outputs.primitives << { x: 920, y: 698, anchor_x: 1, size_px: 20, **TEXT_COLOR,
                            text: "#{MapLab::NAMES[recipe[:profile]]}   /   #{MapLab::NAMES[@lab.layer]}   /   #{recipe[:seed]}" }
    info = "40 × 25     Масштаб ×#{@camera.zoom.round(2)}"
    if @hovered
      offset = Hex.to_offset(@hovered)
      info += "     q #{@hovered.q}   r #{@hovered.r}     Столбец #{offset.col}   Строка #{offset.row}"
      info += "     Расстояние #{Hex.distance(@selected, @hovered)}" if @selected
      if @lab.layer == :field || @lab.layer == :elevation
        info += "     Значение #{@lab.result[@lab.layer][@hovered[:index]].round(3)}"
      end
    end
    outputs.primitives << { x: 0, y: 0, w: MapLab::LEFT, h: 74, path: :solid, **MapLab::PANEL }
    outputs.primitives << { x: 28, y: 65, size_px: 18, text: info, **TEXT_COLOR }
    outputs.primitives << { x: 28, y: 33, size_px: 16, **MapLab::DIM,
                            text: "WASD / ПКМ   Камера       Колесо   Масштаб       ЛКМ   Выбор       Пробел   Вся карта" }
  end
end

module Main
  def tick args
    $game ||= Game.new
    $game.args = args
    $game.tick
  end
end
