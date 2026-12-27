import Config

# The games offered in the lobby and over the API, in display order. The first one is the
# default. Restart the server after changing this list.
config :caissa, :games, [
  Caissa.Games.TicTacToe,
  Caissa.Games.Reversi,
  Caissa.Games.Chess,
  Caissa.Games.ConnectFour,
  Caissa.Games.ColorReversi,
  Caissa.Games.NumberPick
  # mix caissa.gen.game adds new games here
]
