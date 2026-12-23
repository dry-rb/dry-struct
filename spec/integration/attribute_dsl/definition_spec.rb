# frozen_string_literal: true

RSpec.describe Dry::Struct, method: ".attribute" do
  include_context "user type"

  def assert_valid_struct(user)
    expect(user.name).to eql("Jane")
    expect(user.age).to be(21)
    expect(user.address.city).to eql("NYC")
    expect(user.address.zipcode).to eql("123")
  end

  context "when given a pre-defined nested type" do
    it "defines attributes for the constructor" do
      user = user_type[
        name: :Jane, age: "21", address: {city: "NYC", zipcode: 123}
      ]

      assert_valid_struct(user)
    end
  end

  context "when given a block-style nested type" do
    context "when the nested type is not already defined" do
      context "with no superclass type" do
        let(:user_type) do
          Class.new(Dry::Struct) do
            attribute :name, "coercible.string"
            attribute :age, "coercible.integer"
            attribute :address do
              attribute :city, "strict.string"
              attribute :zipcode, "coercible.string"
            end
          end
        end

        it "defines attributes for the constructor" do
          user = user_type[
            name: :Jane, age: "21", address: {city: "NYC", zipcode: 123}
          ]

          assert_valid_struct(user)
        end

        it "defines a nested type" do
          expect { user_type.const_get("Address") }.to_not raise_error
        end
      end

      context "with a superclass type" do
        let(:user_type) do
          Class.new(Dry::Struct) do
            attribute :name, "coercible.string"
            attribute :age, "coercible.integer"
            attribute :address, Test::BaseAddress do
              attribute :city, "strict.string"
              attribute :zipcode, "coercible.string"
            end
          end
        end

        it "defines attributes for the constructor" do
          user = user_type[
            name: :Jane,
            age: "21",
            address: {
              street: "123 Fake Street",
              city: "NYC",
              zipcode: 123
            }
          ]

          assert_valid_struct(user)
          expect(user.address.street).to eq("123 Fake Street")
        end

        it "defines a nested type" do
          expect { user_type.const_get("Address") }.to_not raise_error
        end

        context "optional struct" do
          let(:user_type) do
            Class.new(Dry::Struct) do
              attribute :name, "coercible.string"
              attribute :address, Dry::Struct.optional do
                attribute :city, "string"
              end
            end
          end

          it "accepts nil as input" do
            expect { user_type[name: :Jane, address: nil] }.to_not raise_error
          end
        end
      end
    end

    context "when the nested type is not already defined" do
      before do
        module Test
          module AlreadyDefined
            class User < Dry::Struct
              class Address
              end
            end
          end
        end
      end

      it "raises a Dry::Struct::Error" do
        expect {
          Test::AlreadyDefined::User.attribute(:address) {}
        }.to raise_error(Dry::Struct::Error)
      end
    end
  end

  it "ignores unknown keys" do
    user = user_type[
      name: :Jane, age: "21", address: {city: "NYC", zipcode: 123}, invalid: "foo"
    ]

    assert_valid_struct(user)
  end

  it "merges attributes from the parent struct" do
    user = root_type[
      name: :Jane, age: "21", root: true, address: {city: "NYC", zipcode: 123}
    ]

    assert_valid_struct(user)

    expect(user.root).to be(true)
  end

  context "when no nested attribute block given" do
    it "raises error when type is missing" do
      expect {
        class Test::Foo < Dry::Struct
          attribute :bar
        end
      }.to raise_error(ArgumentError)
    end
  end

  context "when nested attribute block given" do
    it "does not raise error when type is missing" do
      expect {
        class Test::Foo < Dry::Struct
          attribute :bar do
            attribute :foo, "strict.string"
          end
        end
      }.to_not raise_error
    end
  end

  it "raises error when attribute is defined twice" do
    expect {
      class Test::Foo < Dry::Struct
        attribute :bar, "strict.string"
        attribute :bar, "strict.string"
      end
    }.to raise_error(
      Dry::Struct::RepeatedAttributeError,
      "Attribute :bar has already been defined"
    )
  end

  it "allows to redefine attributes in a subclass" do
    expect {
      class Test::Foo < Dry::Struct
        attribute :bar, "strict.string"
      end

      class Test::Bar < Test::Foo
        attribute :bar, "strict.integer"
      end
    }.not_to raise_error
  end

  it "can be chained" do
    class Test::Foo < Dry::Struct
    end

    Test::Foo
      .attribute(:foo, "strict.string")
      .attribute(:bar, "strict.integer")

    foo = Test::Foo.new(foo: "foo", bar: 123)

    expect(foo.foo).to eql("foo")
    expect(foo.bar).to eql(123)
  end

  it "doesn't define readers if methods are present" do
    class Test::Foo < Dry::Struct
      def age
        "#{@attributes[:age]} years old"
      end
    end

    Test::Foo
      .attribute(:age, "strict.integer")

    struct = Test::Foo.new(age: 18)
    expect(struct.age).to eql("18 years old")
  end

  context "with a boolean attribute" do
    it "defines a predicate" do
      class Test::Foo < Dry::Struct
        attribute :valid, "strict.bool"
        attribute :checked, "params.bool"
        attribute :archived, Dry::Types["strict.bool"].default(false)
        attribute :confirmed, Dry::Types["strict.bool"].optional
        attribute? :reviewed, "strict.bool"
      end

      struct = Test::Foo.new(valid: true, checked: "0", confirmed: nil, reviewed: true)

      expect(struct.valid?).to be(true)
      expect(struct.checked?).to be(false)
      expect(struct.archived?).to be(false)
      expect(struct.confirmed?).to be_nil
      expect(struct.reviewed?).to be(true)
    end

    it "defines a predicate for an attribute added after a subclass" do
      class Test::Foo < Dry::Struct
      end

      class Test::Bar < Test::Foo
      end

      Test::Foo.attribute(:valid, "strict.bool")

      expect(Test::Bar.new(valid: true).valid?).to be(true)
    end

    it "doesn't define a predicate if the method is present" do
      class Test::Foo < Dry::Struct
        def valid? = "checked"
      end

      Test::Foo.attribute(:valid, "strict.bool")

      expect(Test::Foo.new(valid: false).valid?).to eql("checked")
    end
  end

  it "doesn't define a predicate for a type that isn't boolean" do
    class Test::Foo < Dry::Struct
      attribute :name, "strict.string"
      attribute :anything, "any"
      attribute :accepted, "strict.true"
    end

    expect(Test::Foo.method_defined?(:name?)).to be(false)
    expect(Test::Foo.method_defined?(:anything?)).to be(false)
    expect(Test::Foo.method_defined?(:accepted?)).to be(false)
  end

  context "attribute?" do
    it "defines omittable keys" do
      class Test::Foo < Dry::Struct
        attribute  :foo, "strict.string"
        attribute? :bar, "strict.string"
      end

      struct = Test::Foo.new(foo: "value")
      expect(struct.foo).to eql("value")
      expect(struct.attributes).not_to have_key(:bar)
      expect(Test::Foo.has_attribute?(:bar)).to be true

      struct = Test::Foo.new(foo: "value", bar: "another value")
      expect(struct.bar).to eql("another value")
    end

    it "defines omittable structs" do
      class Test::Foo < Dry::Struct
        attribute  :foo, "string"
        attribute? :nested do
          attribute :bar, "string"
        end
      end

      struct = Test::Foo.new(foo: "value")
      expect(struct.foo).to eql("value")
      expect(struct.attributes).not_to have_key(:nested)
      expect(Test::Foo.has_attribute?(:nested)).to be true
    end
  end
end
