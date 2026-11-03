# Shared colours and ggplot theme for the lecture figures.
BLUE <- "#2a78d6"
ORANGE <- "#eb6834"
AQUA <- "#1baf7a"
GREY <- "#9a9893"
INK2 <- "#52514e"
SEX_COLORS <- c(female = ORANGE, male = BLUE)

theme_lecture <- function(base_size = 11) {
  theme_minimal(base_size = base_size) +
    theme(
      plot.title = element_text(face = "bold"),
      plot.title.position = "plot",
      plot.subtitle = element_text(colour = INK2),
      panel.grid.minor = element_blank(),
      panel.grid.major = element_line(colour = "#e6e5e1"),
      axis.text = element_text(colour = INK2),
      legend.position = "top",
      legend.justification = "left",
      strip.text = element_text(face = "bold", hjust = 0),
      plot.background = element_rect(fill = "white", colour = NA)
    )
}
theme_set(theme_lecture())

# save as PNG via cairo (consistent fonts across systems)
save_fig <- function(p, path, w = 7, h = 4.8) {
  ggsave(path, p, width = w, height = h, dpi = 160, bg = "white",
         device = grDevices::png, type = if (capabilities("cairo")) "cairo" else "windows")
}
