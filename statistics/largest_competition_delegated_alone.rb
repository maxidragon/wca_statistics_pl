require_relative "abstract/largest_competition_alone_by_role"

class LargestCompetitionDelegatedAlone < LargestCompetitionAloneByRole
  def initialize
    super(role: :delegate)
  end
end
