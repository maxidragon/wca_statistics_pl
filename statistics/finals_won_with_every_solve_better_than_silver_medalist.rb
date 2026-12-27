require_relative "../core/grouped_statistic"
require_relative "../core/events"
require_relative "../core/solve_time"

class FinalsWonWithEverySolveBetterThanSilverMedalist < GroupedStatistic
  MULTI_BLD = %w(333mbf 333mbo).freeze

  def initialize
    @title = "Finals won with every solve better than the silver medalist's best"
    @category = :podiums
    @note = "In other words, the winner's worst solve was better than the silver medalist's best solve. The winner has to complete every attempt of the format, so finals with a DNF, as well as best of 1 and head-to-head finals, are not taken into account. The gap is the difference between these two solves: a time, or moves for Fewest Moves and points for Multi-Blind."
    @table_header = { "Winner" => :left, "Worst solve" => :right, "Silver medalist" => :left, "Best solve" => :right, "Competition" => :left, "Gap" => :right }
  end

  def query
    <<-SQL
      WITH dominant_winners AS (
        SELECT
          winner.id,
          winner.round_id,
          winner.event_id,
          winner.competition_id,
          CONCAT('[', person.name, '](https://www.worldcubeassociation.org/persons/', person.wca_id, ')') winner_link,
          MAX(ra.value) winner_worst
        FROM persons person
        JOIN results winner ON winner.person_id = person.wca_id
        JOIN formats format ON format.id = winner.format_id
        JOIN result_attempts ra ON ra.result_id = winner.id AND ra.value != 0
        WHERE person.sub_id = 1
          AND person.country_id = 'Poland'
          AND winner.round_type_id IN ('c', 'f')
          AND winner.global_pos = 1
          AND format.expected_solve_count > 1 -- Head-to-head has no fixed number of solves, stored as 0.
        GROUP BY winner.id, format.expected_solve_count
        HAVING MIN(ra.value) > 0 AND COUNT(*) = format.expected_solve_count
      )
      SELECT
        winner.event_id,
        winner.winner_link,
        winner.winner_worst,
        MIN(silver.best) silver_best,
        -- Several people may share the second place.
        GROUP_CONCAT(
          CONCAT('[', silver_person.name, '](https://www.worldcubeassociation.org/persons/', silver_person.wca_id, ')')
          ORDER BY silver.best, silver_person.name SEPARATOR ', '
        ) silver_links,
        CONCAT('[', competition.cell_name, '](https://www.worldcubeassociation.org/competitions/', competition.id, '/results/podiums#e', winner.event_id, ')') competition_link
      FROM dominant_winners winner
      JOIN results silver ON silver.round_id = winner.round_id AND silver.global_pos = 2 AND silver.best > 0
      JOIN persons silver_person ON silver_person.wca_id = silver.person_id AND silver_person.sub_id = 1
      JOIN competitions competition ON competition.id = winner.competition_id
      GROUP BY winner.id
      HAVING winner_worst < silver_best
      ORDER BY competition.start_date, competition.id
    SQL
  end

  def transform(query_results)
    finals = query_results.to_a
    finals_by_event = finals.group_by { |final| final["event_id"] }
    [most_finals_by_person(finals)] + Events::ALL.map do |event_id, event_name|
      rows = (finals_by_event[event_id] || [])
        .sort_by.with_index { |final, index| [-gap(final), final["winner_worst"], index] }
        .first(10)
        .map do |final|
          [
            final["winner_link"],
            SolveTime.new(event_id, :single, final["winner_worst"]).clock_format,
            final["silver_links"],
            SolveTime.new(event_id, :single, final["silver_best"]).clock_format,
            final["competition_link"],
            "**#{formatted_gap(final)}**",
          ]
        end
      [event_name, rows]
    end
  end

  private

  def most_finals_by_person(finals)
    rows = finals
      .group_by { |final| final["winner_link"] }
      .sort_by { |winner_link, won| [-won.length, -won.uniq { |final| final["event_id"] }.length, winner_link] }
      .first(20)
      .map { |winner_link, won| [winner_link, won.length, events_with_counts(won)] }
    ["Most finals by person", rows, { "Person" => :left, "Finals" => :right, "Events" => :left }]
  end

  # Event names with the number of finals in each, the most frequent first.
  def events_with_counts(finals)
    counts = finals.map { |final| final["event_id"] }.tally
    Events::ALL.keys
      .select { |event_id| counts.key?(event_id) }
      .sort_by.with_index { |event_id, index| [-counts[event_id], index] }
      .map { |event_id| "#{Events::ALL[event_id]} (#{counts[event_id]})" }
      .join(', ')
  end

  # Centiseconds, moves or Multi-Blind points, depending on the event.
  def gap(final)
    return final["silver_best"] - final["winner_worst"] unless MULTI_BLD.include?(final["event_id"])

    SolveTime.multibld_attempt_to_points(final["winner_worst"]) - SolveTime.multibld_attempt_to_points(final["silver_best"])
  end

  def formatted_gap(final)
    return gap(final).to_s if final["event_id"] == "333fm" || MULTI_BLD.include?(final["event_id"])

    SolveTime.centiseconds_to_clock_format(gap(final))
  end
end
