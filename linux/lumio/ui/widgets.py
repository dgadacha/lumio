"""Composants communs : vignette, carte de vidéo, rangée horizontale, puces."""

from __future__ import annotations

import gi

gi.require_version("Gtk", "4.0")
gi.require_version("Gsk", "4.0")
gi.require_version("Graphene", "1.0")
from gi.repository import Gdk, Graphene, Gsk, Gtk, Pango  # noqa: E402

from .. import fmt  # noqa: E402
from .util import images  # noqa: E402

CARD_WIDTH, CARD_HEIGHT = 256, 144


def _color(red: float, green: float, blue: float, alpha: float = 1.0) -> Gdk.RGBA:
    color = Gdk.RGBA()
    color.red, color.green, color.blue, color.alpha = red, green, blue, alpha
    return color


PLACEHOLDER = _color(0.15, 0.15, 0.17)


class Cover(Gtk.Widget):
    """Image qui remplit un cadre de taille fixe, rognée au besoin.

    `Gtk.Picture` demande la taille de l'image elle-même, ce qui déforme les rangées : ici la
    taille est celle du cadre. Avec `width=0`, la largeur suit le conteneur (bannière).
    """

    __gtype_name__ = "LumioCover"

    def __init__(self, width: int, height: int, radius: float = 8) -> None:
        super().__init__()
        self._width, self._height, self._radius = width, height, radius
        self._texture: Gdk.Texture | None = None
        self._urls: list[str] = []
        self.set_overflow(Gtk.Overflow.HIDDEN)
        if width == 0:
            self.set_hexpand(True)

    def set_urls(self, urls: list[str]) -> None:
        if urls == self._urls:
            return
        self._urls = list(urls)
        self._texture = images.cached(urls)
        self.queue_draw()
        if self._texture is None and urls:
            images.load(urls, lambda texture, wanted=self._urls: self._loaded(texture, wanted),
                        large=self._width == 0 or self._width > CARD_WIDTH)

    def _loaded(self, texture, wanted) -> None:
        if wanted is self._urls and texture is not None:
            self._texture = texture
            self.queue_draw()

    def do_get_request_mode(self):
        return Gtk.SizeRequestMode.CONSTANT_SIZE

    def do_measure(self, orientation, for_size):
        size = self._width if orientation == Gtk.Orientation.HORIZONTAL else self._height
        return size, size, -1, -1

    def do_snapshot(self, snapshot) -> None:
        width, height = self.get_width(), self.get_height()
        if width <= 0 or height <= 0:
            return
        bounds = Graphene.Rect().init(0, 0, width, height)
        clip = Gsk.RoundedRect()
        clip.init_from_rect(bounds, self._radius)
        snapshot.push_rounded_clip(clip)
        snapshot.append_color(PLACEHOLDER, bounds)
        texture = self._texture
        if texture is not None:
            scale = max(width / texture.get_width(), height / texture.get_height())
            drawn_w, drawn_h = texture.get_width() * scale, texture.get_height() * scale
            target = Graphene.Rect().init((width - drawn_w) / 2, (height - drawn_h) / 2, drawn_w, drawn_h)
            snapshot.append_scaled_texture(texture, Gsk.ScalingFilter.TRILINEAR, target)
        snapshot.pop()


def label(text: str, css: str = "", lines: int = 1, selectable: bool = False) -> Gtk.Label:
    widget = Gtk.Label(label=text, xalign=0)
    widget.set_ellipsize(Pango.EllipsizeMode.END)
    if lines > 1:
        widget.set_wrap(True)
        widget.set_wrap_mode(Pango.WrapMode.WORD_CHAR)
        widget.set_lines(lines)
    widget.set_selectable(selectable)
    for name in css.split():
        widget.add_css_class(name)
    return widget


def button(text: str, css: str, action, icon: str | None = None) -> Gtk.Button:
    widget = Gtk.Button()
    if icon:
        box = Gtk.Box(spacing=8)
        box.append(Gtk.Image.new_from_icon_name(icon))
        box.append(Gtk.Label(label=text))
        widget.set_child(box)
    else:
        widget.set_label(text)
    widget.add_css_class(css)
    widget.connect("clicked", lambda *_: action())
    return widget


def icon_button(icon: str, tooltip: str, action) -> Gtk.Button:
    widget = Gtk.Button.new_from_icon_name(icon)
    widget.add_css_class("flat")
    widget.add_css_class("circular")
    widget.set_tooltip_text(tooltip)
    widget.connect("clicked", lambda *_: action())
    return widget


class VideoCard(Gtk.Button):
    """Carte d'une vidéo : vignette, durée, titre, chaîne et vues."""

    def __init__(self, title: str, subtitle: str, image_urls: list[str], action,
                 duration: float | None = None, progress: float | None = None,
                 seen: bool = False, menu: list[tuple[str, object]] | None = None) -> None:
        super().__init__()
        self.add_css_class("card")
        self.set_valign(Gtk.Align.START)
        self.set_halign(Gtk.Align.START)
        self.connect("clicked", lambda *_: action())

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
        box.set_size_request(CARD_WIDTH, -1)
        overlay = Gtk.Overlay()
        cover = Cover(CARD_WIDTH, CARD_HEIGHT)
        cover.set_urls(image_urls)
        overlay.set_child(cover)
        if fmt.duration(duration):
            badge = Gtk.Label(label=fmt.duration(duration), halign=Gtk.Align.END, valign=Gtk.Align.END)
            badge.add_css_class("duration")
            overlay.add_overlay(badge)
        if seen:
            badge = Gtk.Label(label="Vu", halign=Gtk.Align.START, valign=Gtk.Align.START)
            badge.add_css_class("seen")
            overlay.add_overlay(badge)
        if progress:
            bar = Gtk.ProgressBar(fraction=progress, valign=Gtk.Align.END)
            bar.add_css_class("thin")
            overlay.add_overlay(bar)
        box.append(overlay)

        title_label = label(title, "card-title", lines=2)
        # Largeur naturelle sous celle de la vignette : la carte garde ses 256 px quel que soit le titre.
        title_label.set_max_width_chars(22)
        title_label.set_tooltip_text(title)
        box.append(title_label)
        if subtitle:
            sub = label(subtitle, "card-sub")
            sub.set_max_width_chars(26)
            box.append(sub)
        self.set_child(box)

        if menu:
            self._menu = menu
            click = Gtk.GestureClick(button=Gdk.BUTTON_SECONDARY)
            click.connect("pressed", self._open_menu)
            self.add_controller(click)

    def _open_menu(self, gesture, _count, x, y) -> None:
        gesture.set_state(Gtk.EventSequenceState.CLAIMED)
        popover = Gtk.Popover(has_arrow=False)
        popover.set_parent(self)
        rect = Gdk.Rectangle()
        rect.x, rect.y, rect.width, rect.height = int(x), int(y), 1, 1
        popover.set_pointing_to(rect)
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        for text, action in self._menu:
            entry = Gtk.Button(label=text)
            entry.add_css_class("flat")
            entry.get_child().set_xalign(0)

            def run(_button, action=action) -> None:
                popover.popdown()
                action()

            entry.connect("clicked", run)
            box.append(entry)
        popover.set_child(box)
        popover.connect("closed", lambda p: p.unparent())
        popover.popup()


class Shelf(Gtk.Box):
    """Rangée horizontale de cartes, avec son titre et deux flèches pour la faire défiler."""

    def __init__(self, title: str) -> None:
        super().__init__(orientation=Gtk.Orientation.VERTICAL, spacing=4)
        header = Gtk.Box(spacing=6, margin_start=30, margin_end=24)
        heading = label(title, "row-title")
        heading.set_hexpand(True)
        header.append(heading)
        header.append(icon_button("go-previous-symbolic", "Précédentes", lambda: self._page(-1)))
        header.append(icon_button("go-next-symbolic", "Suivantes", lambda: self._page(1)))
        self.append(header)

        self._scroller = Gtk.ScrolledWindow()
        self._scroller.set_policy(Gtk.PolicyType.EXTERNAL, Gtk.PolicyType.NEVER)
        self._scroller.set_propagate_natural_height(True)
        self._cards = Gtk.Box(spacing=4, margin_start=24, margin_end=24)
        self._scroller.set_child(self._cards)
        self.append(self._scroller)
        # Une rangée horizontale avale la molette verticale : on la rend à la page qui la contient.
        wheel = Gtk.EventControllerScroll(flags=Gtk.EventControllerScrollFlags.BOTH_AXES)
        wheel.set_propagation_phase(Gtk.PropagationPhase.CAPTURE)
        wheel.connect("scroll", self._wheel)
        self._scroller.add_controller(wheel)

    def _wheel(self, controller, dx: float, dy: float) -> bool:
        if abs(dy) <= abs(dx):
            return False  # geste horizontal : c'est bien la rangée qui défile
        page = self.get_ancestor(Gtk.ScrolledWindow)
        if page is None:
            return False
        adjustment = page.get_vadjustment()
        if controller.get_unit() == Gdk.ScrollUnit.WHEEL:
            dy *= adjustment.get_page_size() ** (2 / 3)  # le pas que GTK donne à un cran de molette
        limit = adjustment.get_upper() - adjustment.get_page_size()
        adjustment.set_value(max(0.0, min(adjustment.get_value() + dy, limit)))
        return True

    def add(self, card: Gtk.Widget) -> None:
        self._cards.append(card)

    def _page(self, direction: int) -> None:
        adjustment = self._scroller.get_hadjustment()
        step = max(CARD_WIDTH, adjustment.get_page_size() - CARD_WIDTH)
        target = adjustment.get_value() + direction * step
        adjustment.set_value(max(0, min(target, adjustment.get_upper() - adjustment.get_page_size())))


class ChipGroup(Gtk.FlowBox):
    """Puces à choix unique. `on_change` reçoit la valeur choisie."""

    def __init__(self, on_change) -> None:
        super().__init__()
        self.set_selection_mode(Gtk.SelectionMode.NONE)
        self.set_column_spacing(8)
        self.set_row_spacing(8)
        self.set_max_children_per_line(12)
        self.set_homogeneous(False)
        self.set_halign(Gtk.Align.START)
        self._on_change = on_change
        self._buttons: dict[object, Gtk.ToggleButton] = {}
        self._first: Gtk.ToggleButton | None = None

    def add(self, value, text: str, detail: str | None = None, enabled: bool = True) -> None:
        chip = Gtk.ToggleButton()
        chip.add_css_class("chip")
        box = Gtk.Box(spacing=6)
        box.append(Gtk.Label(label=text))
        if detail:
            note = Gtk.Label(label=detail)
            note.add_css_class("chip-detail")
            box.append(note)
        chip.set_child(box)
        chip.set_sensitive(enabled)
        if self._first is None:
            self._first = chip
        else:
            chip.set_group(self._first)
        chip.connect("toggled", lambda c, v=value: c.get_active() and self._on_change(v))
        self._buttons[value] = chip
        child = Gtk.FlowBoxChild(focusable=False)
        child.set_child(chip)
        self.append(child)

    def select(self, value) -> None:
        chip = self._buttons.get(value)
        if chip is not None:
            chip.set_active(True)

    def set_enabled(self, value, enabled: bool) -> None:
        chip = self._buttons.get(value)
        if chip is not None:
            chip.set_sensitive(enabled)


def card_grid() -> Gtk.FlowBox:
    grid = Gtk.FlowBox()
    grid.set_selection_mode(Gtk.SelectionMode.NONE)
    grid.set_homogeneous(True)
    grid.set_max_children_per_line(8)
    grid.set_column_spacing(4)
    grid.set_row_spacing(14)
    grid.set_valign(Gtk.Align.START)
    grid.set_halign(Gtk.Align.START)
    grid.set_margin_start(24)
    grid.set_margin_end(24)
    return grid


def grid_add(grid: Gtk.FlowBox, card: Gtk.Widget) -> None:
    child = Gtk.FlowBoxChild(focusable=False)
    child.set_child(card)
    grid.append(child)


def clear(container) -> None:
    child = container.get_first_child()
    while child is not None:
        following = child.get_next_sibling()
        container.remove(child)
        child = following
