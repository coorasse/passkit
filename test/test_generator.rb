# frozen_string_literal: true

require "rails_helper"

class TestGenerator < ActiveSupport::TestCase
  class BoardingPass < Passkit::ExampleStoreCard
    def pass_type
      :boardingPass
    end

    def boarding_pass
      {transitType: "PKTransitTypeAir"}
    end

    private

    def folder_name
      "example_store_card"
    end
  end

  def test_generate_and_sign_leaves_only_the_pkpass_behind
    pass = Passkit::Pass.create!(klass: Passkit::ExampleStoreCard)

    path = Passkit::Generator.new(pass).generate_and_sign

    assert File.exist?(path)
    refute File.directory?(Passkit::Generator::TMP_FOLDER.join(pass.file_name.to_s))
  ensure
    FileUtils.rm_f(path) if path
  end

  def test_generate_and_sign_removes_the_working_directory_when_signing_fails
    pass = Passkit::Pass.create!(klass: Passkit::ExampleStoreCard)
    generator = Passkit::Generator.new(pass)

    generator.stub(:sign_manifest, -> { raise OpenSSL::PKCS7::PKCS7Error, "bad certificate" }) do
      assert_raises(OpenSSL::PKCS7::PKCS7Error) { generator.generate_and_sign }
    end

    refute File.directory?(Passkit::Generator::TMP_FOLDER.join(pass.file_name.to_s))
  end

  def test_generate_and_sign_writes_a_zip_without_zip64_entries
    pass = Passkit::Pass.create!(klass: Passkit::ExampleStoreCard)

    path = Passkit::Generator.new(pass).generate_and_sign

    Zip::File.open(path) do |zip|
      assert_equal 7, zip.size
      zip.each { |entry| refute entry.zip64?, "#{entry.name} must not be a Zip64 entry, Wallet rejects those" }
    end
  ensure
    FileUtils.rm_f(path) if path
  end

  def test_generate_and_sign_includes_the_boarding_pass_information
    pass = Passkit::Pass.create!(klass: BoardingPass)

    path = Passkit::Generator.new(pass).generate_and_sign
    boarding_pass = Zip::File.open(path) { |zip| JSON.parse(zip.read("pass.json")) }.fetch("boardingPass")

    assert_equal "PKTransitTypeAir", boarding_pass["transitType"]
    assert_equal pass.header_fields.as_json, boarding_pass["headerFields"]
  ensure
    FileUtils.rm_f(path) if path
  end
end
