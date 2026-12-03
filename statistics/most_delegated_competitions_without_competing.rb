require_relative "../core/statistic"

class MostDelegatedCompetitionsWithoutCompeting < Statistic
  def initialize
    @title = "Most delegated competitions without competing"
    @category = :delegating
    @note = "Counts the competitions where the delegate has no results. Only competitions with posted results are counted. Competitions abroad are included."
    @table_header = {
      "Without competing" => :right,
      "Person" => :left,
      "Delegated" => :right,
      "Percentage" => :right,
      "Competitions" => :left
    }
  end

  def query
    <<-SQL
      SELECT
        SUM(delegated.without_competing) without_competing_count,
        CASE
          WHEN user.wca_id IS NOT NULL THEN CONCAT('[', user.name, '](https://www.worldcubeassociation.org/persons/', user.wca_id, ')')
          ELSE user.name
        END person_link,
        COUNT(*) delegated_count,
        GROUP_CONCAT(
          CASE WHEN delegated.without_competing THEN
            CONCAT('[', delegated.cell_name, '](https://www.worldcubeassociation.org/competitions/', delegated.competition_id, ')')
          END
          ORDER BY delegated.start_date
          SEPARATOR ', '
        ) competition_links
      FROM (
        SELECT
          competition_delegate.delegate_id,
          competition.id competition_id,
          competition.cell_name,
          competition.start_date,
          NOT EXISTS (
            SELECT 1
            FROM results result
            JOIN users delegate_user ON delegate_user.wca_id = result.person_id
            WHERE delegate_user.id = competition_delegate.delegate_id
              AND result.competition_id = competition.id
          ) without_competing
        FROM competition_delegates competition_delegate
        JOIN competitions competition ON competition.id = competition_delegate.competition_id
        WHERE competition.show_at_all = 1
          AND competition.cancelled_at IS NULL
          AND competition.start_date < CURDATE()
          AND competition.results_posted_at IS NOT NULL
      ) delegated
      JOIN users user ON user.id = delegated.delegate_id AND user.country_iso2 = 'PL'
      GROUP BY user.id
      HAVING without_competing_count > 0
      ORDER BY without_competing_count DESC, delegated_count ASC, user.name
    SQL
  end

  def transform(query_results)
    query_results.map do |result|
      percentage = 100.0 * result["without_competing_count"] / result["delegated_count"]
      [
        result["without_competing_count"],
        result["person_link"],
        result["delegated_count"],
        format("%.2f%%", percentage),
        result["competition_links"]
      ]
    end
  end
end
