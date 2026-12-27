require 'app/mapgen/map_generator.rb'
require 'app/mapgen/land_export.rb'

class MapLab
  LEFT = 950
  ROW_HEIGHT = 31
  COLORS = [
    { r: 111, g: 195, b: 154 }, { r: 237, g: 175, b: 100 },
    { r: 173, g: 145, b: 220 }, { r: 105, g: 181, b: 211 },
    { r: 217, g: 127, b: 134 }, { r: 186, g: 192, b: 111 },
    { r: 208, g: 150, b: 193 }, { r: 237, g: 203, b: 137 }
  ]
  NAMES = {
    noise: "Шум", regions: "Рост областей", random: "Случайно", demo: "Перешеек",
    continents: "Континенты", pangaea: "Пангея", archipelago: "Архипелаг",
    water: "Пролив", plain: "Равнина", mountain: "Гора",
    value: "Значений", perlin: "Перлина", simplex: "Simplex", worley: "Ворли",
    guided: "Рост по шуму", normal: "Обычные", ridge: "Гребни", turbulence: "Модуль",
    native: "Исходный", fixed: "СКО 0,15",
    terrain: "Местность", areas: "Массивы суши", walkable: "Проходимость",
    raw: "До обработки", field: "Поле суши", elevation: "Высота рельефа"
  }
  TEXT = { r: 235, g: 241, b: 234 }
  DIM = { r: 166, g: 192, b: 202 }
  GOLD = { r: 243, g: 194, b: 116 }
  PANEL = { r: 20, g: 34, b: 46 }
  BUTTON = { r: 34, g: 53, b: 67 }

  attr_reader :result, :layer

  def initialize(map)
    @map = map
    @layer = :terrain
    update(MapRecipe.new)
  end

  def update(recipe)
    @result = MapGenerator.generate(@map, recipe)
    @recipe = recipe
    @layers = [:terrain, :areas, :walkable, :raw]
    @layers << :field if @result[:field]
    @layers << :elevation if @result[:elevation]
    @layer = :terrain unless @layers.include?(@layer)
    @notice = nil
    @buttons = controls
    prepare_colors
  end

  def controls
    buttons = [
      [:seed, "Сид", "Enter", nil],
      [:source, "Метод", "M", MapRecipe::SOURCES.keys],
      [:profile, "Мир", "P", MapRecipe::PROFILES.keys],
      [:layer, "Слой", "Tab", @layers]
    ]
    if [:noise, :guided].include?(@recipe[:source])
      buttons += [
        [:noise, "Шум", "N", MapRecipe::KERNELS.keys],
        [:scale, "Масштаб", "F", [16, 8, 24, 32]],
        [:octaves, "Октавы", "O", [1, 2, 3, 4, 5]],
        [:shape, "Форма октав", "H", MapRecipe::SHAPES],
        [:contrast, "Разброс", "V", MapRecipe::CONTRASTS],
        [:mask, "Маска", "K", [0.0, 0.5, 1.0, 1.5]],
        [:warp, "Искажение", "G", [0, 2, 4, 8]]
      ]
    end
    if @recipe[:source] == :demo
      buttons << [:passage, "Переход", "T", [:water, :plain, :mountain]]
    else
      buttons << [:smooth, "Автомат", "C", nil]
      buttons << [:relief, "Рельеф", "L", nil]
    end
    buttons
  end

  def select(key)
    control = @buttons.find { |b| b[0] == key }
    return unless control
    if key == :seed
      @editing = ""
      return
    end
    if MapRecipe::FILTERS.key?(key)
      active = @recipe[:filters]
      enabled = active.include?(key) ? active - [key] : active + [key]
      update(@recipe.with(filters: MapRecipe::FILTERS.keys.select { |name| enabled.include?(name) }))
      return
    end
    choices = control[3]
    current = key == :layer ? @layer : @recipe[key]
    next_choice = choices[((choices.index(current) || -1) + 1) % choices.length]
    if key == :layer
      @layer = next_choice
      prepare_colors
    else
      changes = { key => next_choice }
      changes[:filters] = [] if next_choice == :demo
      update(@recipe.with(changes))
    end
  end

  def input(inputs)
    k = inputs.keyboard.key_down
    if @editing
      digits = [k.zero, k.one, k.two, k.three, k.four, k.five, k.six, k.seven, k.eight, k.nine]
      digits.each_with_index { |down, i| @editing += i.to_s if down && @editing.length < 6 }
      @editing = @editing[0, @editing.length - 1] if k.backspace && !@editing.empty?
      update(@recipe.with(seed: @editing.to_i)) if k.enter && !@editing.empty?
      @editing = nil if k.escape || k.enter
      return true
    end

    mouse = inputs.mouse
    action = nil
    if mouse.x >= LEFT && mouse.key_down.left
      @buttons.each_with_index do |button, i|
        y = 654 - (i + 1) * ROW_HEIGHT
        action = button[0] if mouse.y >= y && mouse.y < y + ROW_HEIGHT - 3
      end
      action = :export if mouse.y >= 16 && mouse.y <= 55
    end
    if k.r || k.b
      update(@recipe.with(seed: (@recipe[:seed] + (k.r ? 1 : -1)) % 1_000_000))
    end
    if k.e || action == :export
      @notice = LandExport.save(@result) ? "Сохранено в #{LandExport::PATH}" : "Ошибка записи CSV"
    end
    @buttons.each do |key, title, hotkey, choices|
      action = key if k.send(hotkey.downcase.to_sym)
    end
    select(action) if action
    mouse.x >= LEFT
  end

  def prepare_colors
    if @layer == :field || @layer == :elevation
      field = @result[@layer]
      low = field.min
      span = [field.max - low, 0.000001].max
    end
    @colors = @map.cells.map do |cell|
      i = cell[:index]
      case @layer
      when :areas, :walkable
        id = @result[@layer][:labels][i]
        id ? COLORS[id % COLORS.length] : MapView::TERRAIN_COLORS[cell[:terrain]]
      when :field, :elevation
        value = (field[i] - low) / span
        { r: (27 + 221 * value).round, g: (55 + 176 * value).round, b: (88 + 75 * value).round }
      when :raw
        MapView::TERRAIN_COLORS[@result[:raw][i]]
      else
        MapView::TERRAIN_COLORS[cell[:terrain]]
      end
    end
  end

  def color(cell)
    @colors[cell[:index]]
  end

  def render(outputs, mouse)
    @out = outputs.primitives
    box LEFT, 0, 330, 720, PANEL
    label 970, 701, "Параметры карты", 23
    label 1256, 696, "v#{MapRecipe::VERSION}", 16, DIM, 1
    @buttons.each_with_index do |button, i|
      key, title, hotkey = button
      y = 654 - (i + 1) * ROW_HEIGHT
      hover = mouse.x >= LEFT && mouse.y >= y && mouse.y < y + ROW_HEIGHT - 3
      box 965, y, 300, ROW_HEIGHT - 3, hover ? MapView::TERRAIN_COLORS[:water] : BUTTON
      label 975, y + 25, hotkey, 15, GOLD
      label 1027, y + 25, title, 16, DIM
      value = key == :layer ? @layer : @recipe[key]
      if MapRecipe::FILTERS.key?(key)
        value = @recipe[:filters].include?(key) ? "Вкл" : "Выкл"
      end
      value = "#{@editing}_" if key == :seed && @editing
      label 1254, y + 26, (NAMES[value] || value.to_s), 17, TEXT, 1
    end
    areas = @result[:areas][:sizes]
    sizes = @layer == :walkable ? @result[:walkable][:sizes] : areas
    label 970, 238, "ИТОГОВАЯ КАРТА", 15, DIM
    label 1255, 239, @result[:matches] ? "По профилю" : "Вне профиля", 16, @result[:matches] ? COLORS[0] : GOLD, 1
    label 970, 204, "Суша", 18
    label 1255, 205, "#{@result[:land]} / 1000", 18, TEXT, 1
    label 970, 174, "Берег, сторон", 18
    label 1255, 175, @result[:coast].to_s, 18, TEXT, 1
    label 970, 144, @layer == :walkable ? "Проходимых областей" : "Массивов суши", 18
    label 1255, 145, sizes.length.to_s, 18, TEXT, 1
    label 970, 113, sizes.first(5).join("  /  ") + (sizes.length > 5 ? "  ..." : ""), 16, DIM
    label 970, 83, @notice || "B / R   Предыдущий / следующий сид", 15, DIM
    box 965, 16, 300, 39, BUTTON
    label 1115, 46, "E    Сохранить строку CSV", 17, GOLD, 0.5
  end

  def box(x, y, w, h, color)
    @out << { x: x, y: y, w: w, h: h, path: :solid, **color }
  end

  def label(x, y, text, size, color = TEXT, anchor = 0)
    @out << { x: x, y: y, text: text, size_px: size, anchor_x: anchor, **color }
  end
end
