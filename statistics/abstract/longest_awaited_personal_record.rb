require_relative "../../core/grouped_statistic"
require_relative "../../core/events"
require_relative "../../core/solve_time"

# Ranks the waits between two consecutive improvements of a personal record,
# measured either in rounds of the event or in days.
class LongestAwaitedPersonalRecord < GroupedStatistic
  UNITS = {
    rounds: {
      column: "Rounds",
      note: "Counts the rounds of the event a competitor took part in between two consecutive improvements "\
            "of their personal record, without the rounds in which those two records were set. "\
            "Rounds with a missed cutoff count, but for averages the rounds in a format without an average do not. "
    },
    days: {
      column: "Days",
      note: "Counts the days between two consecutive improvements of a personal record, "\
            "from the start of one competition to the start of the other, including any breaks from competing. "
    }
  }.freeze

  # Rounds in these formats give an average to everyone who makes the cutoff.
  AVERAGE_FORMATS = %w(a m).freeze

  def initialize(unit:)
    @unit = unit
    @title = "Longest awaited personal record by #{unit}"
    @category = :results
    @note = UNITS.fetch(unit)[:note] +
      "Singles and averages are counted separately, and equalling a record is not an improvement. "\
      "Records which have not been improved yet are not listed."
    @table_header = {
      UNITS.fetch(unit)[:column] => :right, "Person" => :left, "Type" => :left,
      "Previous PR" => :right, "Set at" => :left, "New PR" => :right, "Improved at" => :left
    }
  end

  def query
    <<-SQL
      SELECT
        event_id,
        format_id,
        CONCAT('[', person.name, '](https://www.worldcubeassociation.org/persons/', person.wca_id, ')') person_link,
        CONCAT('[', competition.cell_name, '](https://www.worldcubeassociation.org/competitions/', competition.id, ')') competition_link,
        competition.start_date,
        best single,
        average
      FROM results
      JOIN persons person ON person.wca_id = person_id AND person.sub_id = 1 AND person.country_id = 'Poland'
      JOIN competitions competition ON competition.id = competition_id
      JOIN round_types round_type ON round_type.id = round_type_id
      ORDER BY competition.start_date, competition.end_date, competition.id, round_type.rank
    SQL
  end

  def transform(query_results)
    results_by_event = query_results.group_by { |result| result["event_id"] }
    Events::ALL.map do |event_id, event_name|
      waits = results_by_event.fetch(event_id, [])
        .group_by { |result| result["person_link"] }
        .flat_map do |_, person_results|
          with_average = person_results.select do |result|
            result["average"] != 0 || AVERAGE_FORMATS.include?(result["format_id"])
          end
          waits_between_records(person_results, "single") + waits_between_records(with_average, "average")
        end
        .sort_by { |wait| [-wait[@unit],wait[:to]["start_date"], wait[:to]["person_link"], wait[:type]] }
        .first(10)
        .map do |wait|
          type, from, to = wait.values_at(:type, :from, :to)
          [
            wait[@unit], to["person_link"], type.capitalize,
            SolveTime.new(event_id, type, from[type]).clock_format, from["competition_link"],
            SolveTime.new(event_id, type, to[type]).clock_format, to["competition_link"]
          ]
        end
      [event_name, waits]
    end
  end

  private

  # Expects one person's results in one event, in chronological order.
  def waits_between_records(results, type)
    records = []
    results.each_with_index do |result, index|
      next unless result[type] > 0
      records << [result, index] if records.empty? || result[type] < records.last.first[type]
    end
    records.each_cons(2)
      .map do |(from, from_index), (to, to_index)|
        {
          rounds: to_index - from_index - 1,
          days: (to["start_date"] - from["start_date"]).to_i,
          type: type, from: from, to: to
        }
      end
      .select { |wait| wait[@unit] > 0 }
  end
end
