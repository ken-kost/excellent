defmodule Excellent.Slots.Samples do
  @moduledoc """
  Lists and reads the demonstration files that ship in the project's `samples/`
  folder so the LiveView can offer a drag-and-drop / tap-to-import affordance.

  Only `.txt` and `.xlsx` files are exposed, and `read_and_parse/1` is hardened
  against path-traversal: the caller must pass a basename that resolves under
  `@samples_dir`.
  """

  alias Excellent.Slots.TextImporter
  alias Excellent.Slots.WorkbookImporter

  @samples_dir Path.expand("../../../samples", __DIR__)
  @allowed_extensions ~w(.txt .xlsx)

  @type sample :: %{name: String.t(), size: non_neg_integer(), type: :text | :workbook, ext: String.t()}

  @spec list() :: [sample()]
  def list do
    case File.ls(@samples_dir) do
      {:ok, names} ->
        names
        |> Enum.reject(&String.starts_with?(&1, "."))
        |> Enum.filter(&(Path.extname(&1) in @allowed_extensions))
        |> Enum.flat_map(&describe/1)
        |> Enum.sort_by(& &1.name)

      {:error, _} ->
        []
    end
  end

  @spec read_and_parse(String.t()) :: {:ok, [map()]} | {:error, term()}
  def read_and_parse(name) when is_binary(name) do
    with {:ok, ext} <- safe_extension(name),
         {:ok, path} <- safe_path(name) do
      case ext do
        ".txt" -> path |> File.read!() |> TextImporter.parse()
        ".xlsx" -> WorkbookImporter.parse(path)
      end
    end
  end

  def read_and_parse(_), do: {:error, :invalid_name}

  defp describe(name) do
    path = Path.join(@samples_dir, name)
    ext = Path.extname(name)

    case File.stat(path) do
      {:ok, %File.Stat{type: :regular, size: size}} ->
        [%{name: name, size: size, type: type_for(ext), ext: ext}]

      _ ->
        []
    end
  end

  defp type_for(".xlsx"), do: :workbook
  defp type_for(_), do: :text

  defp safe_extension(name) do
    ext = Path.extname(name)

    if ext in @allowed_extensions do
      {:ok, ext}
    else
      {:error, :unsupported_extension}
    end
  end

  defp safe_path(name) do
    cond do
      Path.basename(name) != name -> {:error, :invalid_name}
      String.starts_with?(name, ".") -> {:error, :invalid_name}
      true -> verify_under_samples(Path.join(@samples_dir, name))
    end
  end

  defp verify_under_samples(path) do
    expanded = Path.expand(path)
    samples = Path.expand(@samples_dir)

    cond do
      not String.starts_with?(expanded, samples <> "/") -> {:error, :outside_samples}
      not File.regular?(expanded) -> {:error, :not_found}
      true -> {:ok, expanded}
    end
  end
end
