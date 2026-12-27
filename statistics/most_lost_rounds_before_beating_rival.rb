require_relative "../core/grouped_statistic"
require_relative "../core/events"

class MostLostRoundsBeforeBeatingRival < GroupedStatistic
  def initialize
    @title = "Most lost rounds before beating a rival"
    @category = :competing
    @note = "Rounds of any kind in which the rival, of any nationality, placed higher, " \
            "counted until the person placed higher than the rival in a round for the first time. " \
            "Ties count for neither side. Rivals who have not been beaten yet are listed separately. " \
            "With all events combined, a win in any event ends the count, " \
            "and rounds lost at the competition of the first win are not counted."
    @table_header = { "Lost rounds" => :right, "Person" => :left, "Rival" => :left, "First win" => :left }
    @not_beaten_table_header = @table_header.reject { |column, _| column == "First win" }
  end

  # Uses pos, the place within the round: in dual rounds global_pos is
  # the combined place, so it would repeat one outcome in both rounds.
  # Not ordered here: sorting a million rows on disk takes longer than the rest of the query.
  def query
    <<-SQL
      SELECT
        result.round_id,
        result.event_id,
        competition.id competition_id,
        competition.cell_name competition_name,
        competition.start_date,
        round_type.rank round_rank,
        person.wca_id,
        person.name person_name,
        person.country_id = 'Poland' is_polish,
        result.pos place
      FROM (
        SELECT DISTINCT polish_result.round_id
        FROM persons polish_person
        JOIN results polish_result ON polish_result.person_id = polish_person.wca_id
        WHERE polish_person.country_id = 'Poland' AND polish_person.sub_id = 1
      ) AS rounds_with_polish_people
      JOIN results result ON result.round_id = rounds_with_polish_people.round_id
      JOIN persons person ON person.wca_id = result.person_id AND person.sub_id = 1
      JOIN competitions competition ON competition.id = result.competition_id
      JOIN round_types round_type ON round_type.id = result.round_type_id
    SQL
  end

  def transform(query_results)
    rounds = load_rounds(query_results)
    rounds_by_event = rounds.group_by { |round| round[:event_id] }
    # The order of rounds of different events is unknown, so a competition is handled as a whole.
    competitions = rounds.chunk_while { |a, b| a[:competition] == b[:competition] }

    rivals_groups("All events", competitions) + Events::ALL.flat_map do |event_id, event_name|
      rivals_groups(event_name, rounds_by_event.fetch(event_id, []).each_slice(1))
    end
  end

  private

  # Around a million rows, so people are kept as indices and rows are not cached.
  # Returns rounds in chronological order, each with its results ordered by place.
  def load_rounds(query_results)
    @people = []
    person_indices = {}
    rounds = {}
    query_results.each(as: :array, cache_rows: false) do |round_id, event_id, competition_id, competition_name, start_date, round_rank, wca_id, person_name, is_polish, place|
      person = person_indices[wca_id] ||= @people.push([person_name, wca_id]).size - 1
      round = rounds[round_id] ||= {
        order: [start_date, competition_id, event_id, round_rank, round_id],
        event_id: event_id, competition: [competition_name, competition_id], results: [],
      }
      round[:results] << [place, person, is_polish == 1]
    end

    rounds.values.sort_by { |round| round[:order] }.each do |round|
      results = round.delete(:results).sort_by(&:first)
      round[:places] = results.map { |place, _, _| place }
      round[:people] = results.map { |_, person, _| person }
      round[:polish] = results.each_index.select { |index| results[index].last }
    end
  end

  # Takes groups of rounds in chronological order. Within a group wins go before losses.
  def rivals_groups(name, round_groups)
    lost_rounds = Hash.new(0) # pair => losses so far, nil once the rival has been beaten
    beaten = []
    round_groups.each do |rounds|
      rounds.each do |round|
        each_pair(round, :won) do |pair|
          lost = lost_rounds[pair]
          beaten << [lost, pair, round[:competition]] if lost && lost > 0
          lost_rounds[pair] = nil
        end
      end
      rounds.each do |round|
        each_pair(round, :lost) do |pair|
          lost = lost_rounds[pair]
          lost_rounds[pair] = lost + 1 if lost
        end
      end
    end

    not_beaten = lost_rounds.filter_map { |pair, lost| [lost, pair] if lost && lost > 0 }

    [
      [name, top_rivalries(beaten)],
      ["#{name} – not beaten yet", top_rivalries(not_beaten), @not_beaten_table_header],
    ]
  end

  def top_rivalries(rivalries)
    rivalries
      .sort_by.with_index { |(lost, _, _), index| [-lost, index] }
      .first(20)
      .map do |lost, pair, competition|
        person, rival = pair.divmod(@people.size).map { |index| person_link(index) }
        [lost, person, rival, *(competition_link(*competition) if competition)]
      end
  end

  # Yields a number encoding [person, rival] for every rival the given Polish people won with or lost to.
  # People in a round are ordered by place, so those are the ones after or before the person.
  def each_pair(round, outcome)
    people = round[:people]
    places = round[:places]
    round[:polish].each do |position|
      offset = people[position] * @people.size
      place = places[position]
      if outcome == :won
        rival_position = people.size - 1
        while places[rival_position] > place
          yield offset + people[rival_position]
          rival_position -= 1
        end
      else
        rival_position = 0
        while places[rival_position] < place
          yield offset + people[rival_position]
          rival_position += 1
        end
      end
    end
  end

  def competition_link(name, id)
    "[#{name}](https://www.worldcubeassociation.org/competitions/#{id})"
  end

  def person_link(index)
    name, wca_id = @people[index]
    "[#{name}](https://www.worldcubeassociation.org/persons/#{wca_id})"
  end
end
